import SwiftUI
import AVFoundation
import UIKit
import Network

/* ======= dish videos (ui/Video.kt): kept on the phone after the first download, one looping muted player per screen ======= */

/* dish videos are stored in Caches/video (up to ~400 MB): a swipe back plays at once, without downloading again */
enum VideoCache {
    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("video", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private static var running: Set<URL> = []
    private static let q = DispatchQueue(label: "uno.video.cache")

    static func file(_ u: URL) -> URL {
        let name = u.absoluteString.data(using: .utf8)!.base64EncodedString().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
        return dir.appendingPathComponent(String(name.suffix(120)) + ".mp4")
    }
    /* the local copy if it is there; otherwise the network URL (and the copy starts downloading in the background) */
    static func url(_ u: URL) -> URL {
        let f = file(u)
        if FileManager.default.fileExists(atPath: f.path) { return f }
        fetch(u)
        return u
    }
    static func fetch(_ u: URL, done: (() -> Void)? = nil) {
        let f = file(u)
        if FileManager.default.fileExists(atPath: f.path) { done?(); return }
        var go = false
        q.sync { if !running.contains(u) { running.insert(u); go = true } }
        guard go else { done?(); return }
        URLSession.shared.downloadTask(with: u) { tmp, resp, _ in
            defer { q.sync { _ = running.remove(u) }; done?() }
            guard let tmp = tmp, (resp as? HTTPURLResponse)?.statusCode == 200 else { return }
            try? FileManager.default.moveItem(at: tmp, to: f)
            trim()
        }.resume()
    }
    /* keep the folder under 400 MB: the oldest copies go first */
    private static func trim() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return }
        var all = files.compactMap { f -> (URL, Int, Date)? in
            guard let v = try? f.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return nil }
            return (f, v.fileSize ?? 0, v.contentModificationDate ?? .distantPast)
        }
        var total = all.reduce(0) { $0 + $1.1 }
        all.sort { $0.2 < $1.2 }
        while total > 400 * 1024 * 1024, let first = all.first { try? fm.removeItem(at: first.0); total -= first.1; all.removeFirst() }
    }
}

/* every dish video is fetched once in the background (on Wi-Fi, one at a time), so it never stutters while still downloading */
enum VideoPreload {
    private static var started = false
    private static var monitor: NWPathMonitor?
    static func start(_ urls: [URL]) {
        if started || urls.isEmpty { return }
        started = true
        let m = NWPathMonitor(); monitor = m
        m.pathUpdateHandler = { p in
            m.cancel()
            if p.isExpensive || p.isConstrained { started = false; return }      // mobile data: no
            var list: [URL] = []; for u in urls where !list.contains(u) { list.append(u) }
            func next(_ i: Int) { if i < list.count { VideoCache.fetch(list[i]) { next(i + 1) } } else { started = false } }
            next(0)
        }
        m.start(queue: DispatchQueue.global(qos: .background))
    }
}

/* a looping, muted player; [first] becomes true when the first frame is on screen (the photo stays until then: no black flash) */
final class LoopPlayer: ObservableObject {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private(set) var url: URL?
    @Published var shownFor: URL? = nil
    init() { player.isMuted = true; player.actionAtItemEnd = .advance; player.preventsDisplaySleepDuringVideoPlayback = false }
    func play(_ u: URL) {
        if url == u { player.play(); return }
        stop()
        url = u
        let item = AVPlayerItem(url: VideoCache.url(u))
        item.preferredForwardBufferDuration = 3
        looper = AVPlayerLooper(player: player, templateItem: item)
        player.play()
    }
    func pause() { player.pause() }
    func resume() { if url != nil { player.play() } }
    func stop() { player.pause(); looper?.disableLooping(); looper = nil; player.removeAllItems(); url = nil; shownFor = nil }
    var muted: Bool { get { player.isMuted } set { player.isMuted = newValue } }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var pl: AVPlayerLayer { layer as! AVPlayerLayer }
    private var obs: NSKeyValueObservation?
    var onReady: (() -> Void)?
    func attach(_ p: AVPlayer, fill: Bool) {
        if pl.player !== p { pl.player = p }
        pl.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        if obs == nil {
            obs = pl.observe(\.isReadyForDisplay, options: [.new]) { [weak self] l, _ in
                if l.isReadyForDisplay { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self?.onReady?() } }
            }
        }
    }
}

struct VideoSurface: UIViewRepresentable {
    @ObservedObject var lp: LoopPlayer
    var fill = true
    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView(); v.backgroundColor = .clear; v.isUserInteractionEnabled = false
        v.attach(lp.player, fill: fill)
        return v
    }
    func updateUIView(_ v: PlayerUIView, context: Context) {
        v.attach(lp.player, fill: fill)
        let lp = self.lp
        v.onReady = { if let u = lp.url, lp.shownFor != u { lp.shownFor = u } }
        if v.pl.isReadyForDisplay, let u = lp.url, lp.shownFor != u { DispatchQueue.main.async { lp.shownFor = u } }
    }
}

/* photos: downloaded once, kept in memory and in the URL cache */
final class ImageStore {
    static let shared = ImageStore()
    private let mem = NSCache<NSURL, UIImage>()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 40 << 20, diskCapacity: 300 << 20, diskPath: "uno-img")
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()
    init() { mem.countLimit = 120 }
    func cached(_ u: URL) -> UIImage? { mem.object(forKey: u as NSURL) }
    func load(_ u: URL) async -> UIImage? {
        if let i = cached(u) { return i }
        if u.scheme == "data" {
            guard let c = u.absoluteString.range(of: ","), let d = Data(base64Encoded: String(u.absoluteString[c.upperBound...])), let i = UIImage(data: d) else { return nil }
            mem.setObject(i, forKey: u as NSURL); return i
        }
        guard let res = try? await session.data(from: u), let i = UIImage(data: res.0) else { return nil }
        let img = i.preparingForDisplay() ?? i
        mem.setObject(img, forKey: u as NSURL)
        return img
    }
}

struct RemoteImage: View {
    let url: URL?
    var fill = true
    @State private var img: UIImage?
    var body: some View {
        /* takes exactly the space it is given: a filled photo is cut to it instead of widening the layout */
        Color.clear
            .overlay(Group {
                if let i = img ?? url.flatMap({ ImageStore.shared.cached($0) }) {
                    Image(uiImage: i).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                }
            })
            .clipped()
        .task(id: url) {
            guard let u = url else { img = nil; return }
            if let c = ImageStore.shared.cached(u) { img = c; return }
            img = await ImageStore.shared.load(u)
        }
    }
}
