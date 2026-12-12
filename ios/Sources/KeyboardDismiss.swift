import UIKit
import WebKit

/* The keyboard closes when the guest taps anywhere outside a text field, or scrolls.
   The phone-number keypad has no Return key, so without this it stayed open and covered the tab bar. */
final class KeyboardDismiss: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismiss()
    private var installed = Set<ObjectIdentifier>()

    static func install() {
        UIScrollView.appearance().keyboardDismissMode = .interactive
        DispatchQueue.main.async { shared.attach() }
        /* number keypads get a "Done" bar above them */
        NotificationCenter.default.addObserver(shared, selector: #selector(began(_:)), name: UITextField.textDidBeginEditingNotification, object: nil)
    }

    @objc private func began(_ n: Notification) {
        guard let f = n.object as? UITextField, f.inputAccessoryView == nil,
              [.phonePad, .numberPad, .decimalPad, .asciiCapableNumberPad].contains(f.keyboardType) else { return }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        bar.sizeToFit()
        let done = UIBarButtonItem(title: L.t("done"), style: .done, target: f, action: #selector(UIResponder.resignFirstResponder))
        bar.items = [UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil), done]
        f.inputAccessoryView = bar
        f.reloadInputViews()
    }

    private func attach() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows where !installed.contains(ObjectIdentifier(w)) {
                let g = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
                g.cancelsTouchesInView = false   // buttons and links still get the tap
                g.delegate = self
                w.addGestureRecognizer(g)
                installed.insert(ObjectIdentifier(w))
            }
        }
    }

    @objc private func tap(_ g: UITapGestureRecognizer) {
        g.view?.endEditing(true)
    }

    /* a tap on another text field just moves the cursor there; web pages (staff screens) handle their own keyboard */
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let x = v {
            if x is UITextField || x is UITextView || x is WKWebView { return false }
            v = x.superview
        }
        return true
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
