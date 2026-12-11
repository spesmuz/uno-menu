package uz.uno.airways.ui

import android.graphics.RuntimeShader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import uz.uno.airways.R
import uz.uno.airways.data.Repo
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The menu's background for the chosen theme (index.html #menuView / #sky per html.th-*).
 * [moving] = false (a page covers the menu, the app is in the background) stops every animation, so nothing is drawn needlessly.
 */
/** true while the app is on screen (MainActivity onResume / onPause) */
object AppLife { var resumed by mutableStateOf(true); var swiping by mutableStateOf(false); var slides by mutableIntStateOf(0); var detailOpen by mutableStateOf(false) }

@Composable
fun ThemeBackdrop(moving0: Boolean, modifier: Modifier = Modifier) {
    // phones: the background keeps moving all the time, also while a card slides (stopping it there looked like a freeze);
    // restaurant tablets (tablet mode — approved, unchanged): drawn once, stands still —
    // except the New Year sky: its moving layer is only stars, garland bulbs and falling snow (the trees and sky stay a still picture)
    val moving = moving0 && (!Repo.tabletMode || Th.p.id == "yangiyil")
    // drawn into its own GPU layer: while nothing in it changes the screen just reuses that picture instead of
    // re-running the shader / re-drawing the images under every moving card (the liquid flow cost a full frame on tablets)
    val m = modifier.graphicsLayer { compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen }
    when (Th.p.id) {
        "aurora" -> Aurora(moving && AppLife.resumed, m)
        "boarding" -> Boarding(moving && AppLife.resumed, m)
        "liquid" -> Liquid(moving && AppLife.resumed, m)
        "yangiyil" -> WinterSky(moving && AppLife.resumed, m)
        else -> Box(modifier.fillMaxSize().background(C.ink).drawBehind {
            // radial-gradient(ellipse 110% 46% at 50% 26%, rgba(232,176,75,.09), transparent 70%)
            drawRect(Brush.radialGradient(listOf(Color(0xFFE8B04B).copy(alpha = .09f), Color.Transparent), center = Offset(size.width / 2, size.height * .26f), radius = size.width * .77f), size = size)
        })
    }
}

/** a slow 0→1 loop that stands still while [moving] is false */
@Composable
private fun loop(moving: Boolean, ms: Int): State<Float> {
    val v = remember { mutableFloatStateOf(0f) }
    LaunchedEffect(moving, ms) {
        if (!moving) return@LaunchedEffect
        val start = withFrameMillis { it } - (v.floatValue * ms).toLong()
        while (isActive) { val now = withFrameMillis { it }; v.floatValue = ((now - start) % ms) / ms.toFloat() }
    }
    return v
}

private fun DrawScope.tile(img: ImageBitmap, top: Float, h: Float, alpha: Float, dx: Float = 0f, dy: Float = 0f, tileW: Float = 512f, tileH: Float = 512f) {
    val sh = ImageShader(img, TileMode.Repeated, TileMode.Repeated)
    val m = android.graphics.Matrix().apply { setScale(tileW / img.width, tileH / img.height); postTranslate(dx, top + dy) }
    sh.setLocalMatrix(m)
    drawRect(ShaderBrush(sh), Offset(0f, top), Size(size.width, h), alpha = alpha)
}

/* ---------------- Aurora: night sky, northern lights, their reflection in the sea ---------------- */
@Composable
private fun Aurora(moving: Boolean, modifier: Modifier) {
    val stars = ImageBitmap.imageResource(R.drawable.th_stars)
    val stars2 = ImageBitmap.imageResource(R.drawable.th_stars2)
    val a1 = ImageBitmap.imageResource(R.drawable.th_aur1)
    val a2 = ImageBitmap.imageResource(R.drawable.th_aur2)
    val r1 = ImageBitmap.imageResource(R.drawable.th_aur1r)
    val r2 = ImageBitmap.imageResource(R.drawable.th_aur2r)
    val starsR = ImageBitmap.imageResource(R.drawable.th_starsr)
    val waves = ImageBitmap.imageResource(R.drawable.th_waves)
    val t1 by loop(moving, 90_000)
    val t2 by loop(moving, 130_000)
    val tw by loop(moving, 6_400)
    val wv by loop(moving, 9_000)
    Canvas(modifier.fillMaxSize()) {
        val w = size.width; val h = size.height; val d = density
        val hz = h * .72f
        drawRect(Brush.verticalGradient(0f to Color(0xFF010208), .34f to Color(0xFF030719), .58f to Color(0xFF071230), .70f to Color(0xFF0D1C40),
            .719f to Color(0xFF132A52), .721f to Color(0xFF07112A), .82f to Color(0xFF040A1D), 1f to Color(0xFF01040C)))
        // stars (the second layer twinkles)
        tile(stars, 0f, hz, 1f, tileW = 512 * d, tileH = 512 * d)
        val tv = .25f + .75f * (.5f - .5f * kotlin.math.cos(tw * 2 * Math.PI.toFloat()))
        tile(stars2, 0f, hz, tv, dx = 180 * d, dy = 90 * d, tileW = 512 * d, tileH = 512 * d)
        // fade the stars toward the horizon
        drawRect(Brush.verticalGradient(0f to Color.Transparent, hz * .55f / h to Color.Transparent, .92f * hz / h to Color(0xC0071230), hz / h to Color(0xFF0D1C40), endY = h), Offset.Zero, Size(w, hz))
        // the lights: 1600 px wide strips (in CSS px) sliding left, screen-blended
        val px = d   // 1 CSS px ≈ 1 dp
        fun band(img: ImageBitmap, top: Float, hh: Float, t: Float, a: Float, rev: Boolean, flip: Boolean) {
            val tileW = 1600 * px
            val phase = (if (rev) 1 - t else t)
            val sy = 1f + .14f * sin(phase * Math.PI.toFloat())
            val dx = -phase * tileW
            withTransform({ if (!flip) scale(1f, sy, Offset(w / 2, top + hh)) else scale(1f, sy, Offset(w / 2, top)) }) {
                var x = dx
                while (x < w) { drawImage(img, IntOffset.Zero, IntSize(img.width, img.height), IntOffset(x.toInt(), top.toInt()), IntSize(tileW.toInt() + 1, hh.toInt()), alpha = a, blendMode = BlendMode.Screen); x += tileW }
            }
        }
        band(a2, h * .24f, h * .62f, t2, .7f, true, false)
        band(a1, h * .20f, h * .70f, t1, .95f, false, false)
        // sea: reflected stars, reflected lights, waves
        clipRect(0f, hz, w, h) {
            val seaH = h - hz
            tile(starsR, hz, seaH, .45f, tileW = 512 * d, tileH = 512 * d)
            band(r2, hz - seaH * .5f, seaH * 2.214f, t2, .4f, true, true)
            band(r1, hz - seaH * .643f, seaH * 2.5f, t1, .75f, false, true)
            tile(waves, hz, seaH, .5f, dy = -256 * px + wv * 256 * px, tileW = 512 * px, tileH = 256 * px)
            drawRect(Brush.verticalGradient(listOf(Color(0x14000000), Color(0x8001040C), Color(0xB301040C)), startY = hz, endY = h), Offset(0f, hz), Size(w, seaH))
        }
        // the horizon line glowing green
        drawRect(Brush.radialGradient(listOf(Color(0x2946DCAA), Color.Transparent), center = Offset(w / 2, hz), radius = w * .7f), Offset(0f, hz - h * .15f), Size(w, h * .3f))
        drawRect(Color(0x5978FFD2), Offset(0f, hz - 1), Size(w, 2f * d / 2f))
    }
}


/* ---------------- Boarding pass: night earth with its blue rim, flight routes, planes ---------------- */
@Composable
private fun Boarding(moving: Boolean, modifier: Modifier) {
    val city = ImageBitmap.imageResource(R.drawable.th_city)
    val dash by loop(moving, 2_200)
    val p1 by loop(moving, 16_000)
    val p2 by loop(moving, 21_000)
    val p3 by loop(moving, 25_000)
    val pulse by loop(moving, 2_600)
    val cityA by loop(moving, 8_000)
    val routes = remember {
        listOf(
            Path().apply { moveTo(120f, 700f); quadraticBezierTo(520f, 260f, 980f, 420f); quadraticBezierTo(1440f, 580f, 1520f, 220f) },
            Path().apply { moveTo(80f, 260f); quadraticBezierTo(640f, 520f, 1180f, 680f); quadraticBezierTo(1720f, 840f, 1560f, 760f) },
            Path().apply { moveTo(300f, 880f); quadraticBezierTo(760f, 120f, 1500f, 480f) },
        )
    }
    val measures = remember(routes) { routes.map { PathMeasure().apply { setPath(it, false) } } }
    val plane = remember {
        Path().apply {
            moveTo(2f, 0f); lineTo(-6f, -11f); lineTo(-2f, -11f); lineTo(9f, 0f); lineTo(-2f, 11f); lineTo(-6f, 11f); close()
            moveTo(-12f, 0f); lineTo(-15f, -5f); lineTo(-12f, -5f); lineTo(-8f, 0f); lineTo(-12f, 5f); lineTo(-15f, 5f); close()
            moveTo(-14f, -1f); lineTo(14f, -1f); lineTo(14f, 1f); lineTo(-14f, 1f); close()
        }
    }
    Canvas(modifier.fillMaxSize()) {
        val w = size.width; val h = size.height; val d = density
        drawRect(Brush.verticalGradient(0f to Color(0xFF02040C), .6f to Color(0xFF06102A), 1f to Color(0xFF081634)))
        // soft colour clouds
        drawRect(Brush.radialGradient(listOf(Color(0x2E506EFF), Color.Transparent), center = Offset(w * .18f, h * .10f), radius = w * .6f))
        drawRect(Brush.radialGradient(listOf(Color(0x1FFFAA5A), Color.Transparent), center = Offset(w * .88f, h * .18f), radius = w * .5f))
        // map grid every 90 CSS px
        val step = 90 * d
        val gc = Color(0x0B8CB4FF)
        var x = 0f; while (x < w) { drawRect(gc, Offset(x, 0f), Size(1f, h)); x += step }
        var y = 0f; while (y < h) { drawRect(gc, Offset(0f, y), Size(w, 1f)); y += step }
        // the earth: a huge circle below the screen with a glowing blue atmosphere
        val vmax = max(w, h) / 100f
        val c = Offset(w / 2, h + 112 * vmax)
        val R = 142 * vmax
        drawCircle(Brush.radialGradient(0f to Color(0xFF040915), 125f / 142 to Color(0xFF071434), 127.6f / 142 to Color(0xD93C8CFF), 127.9f / 142 to Color(0xF296D2FF),
            128.6f / 142 to Color(0x73468CFF), 132f / 142 to Color(0x2E285ADC), 1f to Color.Transparent, center = c, radius = R), R, c)
        // city lights on the dark side, gently breathing
        val cityTop = h * .58f
        val ca = .65f + .3f * (.5f - .5f * kotlin.math.cos(cityA * 2 * Math.PI.toFloat()))
        clipPath(Path().apply { addOval(androidx.compose.ui.geometry.Rect(c, 124 * vmax)) }) {
            val cw = 1600 * d; val chh = cw * 460f / 1600f
            var cx = 0f; while (cx < w) { drawImage(city, IntOffset.Zero, IntSize(city.width, city.height), IntOffset(cx.toInt(), (h - chh).toInt().coerceAtLeast(cityTop.toInt())), IntSize(cw.toInt() + 1, chh.toInt()), alpha = ca); cx += cw }
        }
        // routes, airports and planes on a 1600×900 map scaled to cover the screen (preserveAspectRatio slice)
        val sc = max(w / 1600f, h / 900f)
        val ox = (w - 1600 * sc) / 2; val oy = (h - 900 * sc) / 2
        translate(ox, oy) {
            withTransform({ scale(sc, sc, Offset.Zero) }) {
                val cols = listOf(Color(0x61F5C842), Color(0x5996BEFF), Color(0x38FFFFFF))
                routes.forEachIndexed { i, p ->
                    drawPath(p, cols[i], style = Stroke(width = 2f, cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2f, 12f), -dash * 56f * (2.2f / listOf(2.2f, 2.8f, 3.4f)[i]))))
                }
                val ports = listOf(Offset(120f, 700f) to 0f, Offset(980f, 420f) to .6f, Offset(1520f, 220f) to 1.2f, Offset(80f, 260f) to .3f,
                    Offset(1180f, 680f) to .9f, Offset(1560f, 760f) to 1.5f, Offset(300f, 880f) to .4f, Offset(1500f, 480f) to 1.1f)
                ports.forEach { (o, b) ->
                    val ph = ((pulse * 2.6f + 2.6f - b) % 2.6f) / 2.6f
                    val k = .5f - .5f * kotlin.math.cos(ph * 2 * Math.PI.toFloat())
                    drawCircle(Color(0xFFF5C842).copy(alpha = 1f - .65f * k), 3f + 4f * k, o)
                }
                listOf(Triple(0, p1, 1f), Triple(1, (p2 + 7f / 21f) % 1f, .8f), Triple(2, (p3 + 12f / 25f) % 1f, .6f)).forEach { (i, t, a) ->
                    val m = measures[i]; val len = m.length
                    val pos = m.getPosition(t * len); val tan = m.getTangent(t * len)
                    val ang = Math.toDegrees(kotlin.math.atan2(tan.y, tan.x).toDouble()).toFloat()
                    translate(pos.x, pos.y) { rotate(ang, Offset.Zero) { drawPath(plane, Color(0xFFF5C842).copy(alpha = a)) } }
                }
                // compass rose
                translate(1440f, 120f) {
                    val cc = Color(0x29A0BEFF)
                    drawCircle(cc, 70f, Offset.Zero, style = Stroke(1f))
                    drawCircle(cc, 52f, Offset.Zero, style = Stroke(1f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2f, 6f))))
                    drawLine(cc, Offset(0f, -86f), Offset(0f, 86f)); drawLine(cc, Offset(-86f, 0f), Offset(86f, 0f))
                }
            }
        }
    }
}


/* ---------------- Liquid glass: flowing black-and-white chrome ---------------- */
private const val LIQUID_SKSL = """
uniform float2 R; uniform float T;
float h(float2 p){return fract(sin(dot(p,float2(127.1,311.7)))*43758.5453);}
float n(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+float2(1,0)),f.x),mix(h(i+float2(0,1)),h(i+float2(1,1)),f.x),f.y);}
float fb(float2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*n(p);p=float2x2(1.6,1.2,-1.2,1.6)*p;a*=.5;}return v;}
float F(float2 p){float2 q=float2(fb(p+float2(0.,T*.05)),fb(p+float2(5.2,1.3)-T*.04));float2 r=float2(fb(p+3.*q+float2(1.7,9.2)+T*.03),fb(p+3.*q+float2(8.3,2.8)));return fb(p+3.5*r);}
half4 main(float2 fc){
  float2 g=float2(fc.x,R.y-fc.y);
  float2 uv=(g-.5*R)/min(R.x,R.y)*.75;float e=.01;float f=F(uv);
  float fx=F(uv+float2(e,0.))-f,fy=F(uv+float2(0.,e))-f;float3 N=normalize(float3(-fx*30.,-fy*30.,1.));
  float band=.5+.5*sin(f*9.+N.x*2.);float3 L=normalize(float3(-.4,.6,.7));float sp=pow(max(dot(reflect(-L,N),float3(0,0,1)),0.),24.);
  float c=mix(.02,.88,smoothstep(.4,.98,band))*(.5+.5*N.z)+sp*.8;
  float3 col=float3(c);col+=float3(.25,.5,.9)*sp*.25*smoothstep(.6,1.,band);
  return half4(half3(pow(col,float3(1.15))),1.);
}
"""

@Composable
private fun Liquid(moving: Boolean, modifier: Modifier) {
    Box(modifier.fillMaxSize().background(Color(0xFF060606))) {
        if (Build.VERSION.SDK_INT >= 33) LiquidShader(moving) else LiquidFallback(moving)
        // vignette: radial-gradient(120% 80% at 50% 45%, transparent 40%, rgba(0,0,0,.55)) + top/bottom shade
        Canvas(Modifier.fillMaxSize()) {
            drawRect(Brush.radialGradient(.4f to Color.Transparent, 1f to Color(0x8C000000), center = Offset(size.width / 2, size.height * .45f), radius = max(size.width, size.height) * .7f))
            drawRect(Brush.verticalGradient(0f to Color(0x59000000), .22f to Color.Transparent, .78f to Color.Transparent, 1f to Color(0x73000000)))
        }
    }
}

/** the web's WebGL flow as an Android 13+ runtime shader; drawn at a quarter of the screen size (it is soft anyway) about 15 times a second */
@RequiresApi(33)
@Composable
private fun LiquidShader(moving: Boolean) {
    val shader = remember { RuntimeShader(LIQUID_SKSL) }
    val brush = remember(shader) { ShaderBrush(shader) }
    var time by remember { mutableFloatStateOf(3f) }
    LaunchedEffect(moving) {
        if (!moving) return@LaunchedEffect
        var last = withFrameMillis { it }
        while (isActive) { delay(66); val now = withFrameMillis { it }; time += (now - last) / 1000f; last = now }
    }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val k = 4f
        Canvas(Modifier.size(maxWidth / k, maxHeight / k).graphicsLayerScale(k)) {
            shader.setFloatUniform("R", size.width, size.height)
            shader.setFloatUniform("T", time)
            drawRect(brush)
        }
    }
}

private fun Modifier.graphicsLayerScale(k: Float): Modifier = this.graphicsLayer { scaleX = k; scaleY = k; transformOrigin = TransformOrigin(0f, 0f) }

/** older phones: the web's CSS fallback, a slowly turning blurred chrome sweep */
@Composable
private fun LiquidFallback(moving: Boolean) {
    val t by loop(moving, 40_000)
    val stops = remember {
        listOf(0f to Color(0xFF0B0B0B), .08f to Color(0xFFF2F2F2), .15f to Color(0xFF1A1A1A), .22f to Color(0xFF888888), .30f to Color(0xFF050505),
            .37f to Color(0xFFD9D9D9), .46f to Color(0xFF111111), .55f to Color(0xFFBDBDBD), .64f to Color(0xFF080808), .72f to Color(0xFFEEEEEE),
            .82f to Color(0xFF151515), .90f to Color(0xFF9A9A9A), 1f to Color(0xFF0B0B0B)).toTypedArray()
    }
    Canvas(Modifier.fillMaxSize().then(if (Build.VERSION.SDK_INT >= 31) Modifier.blurCompat() else Modifier)) {
        val c = Offset(size.width * .3f, size.height * .4f)
        rotate(t * 360f, c) {
            val r = max(size.width, size.height) * 1.4f
            drawRect(Brush.sweepGradient(*stops, center = c), Offset(c.x - r, c.y - r), Size(2 * r, 2 * r), alpha = .9f)
        }
    }
}

private fun Modifier.blurCompat(): Modifier = this.blur(24.dp)


/* ======= New Year: a snowy winter night in a pine forest — stars, a garland of glowing bulbs across the top, warm lights,
   three layers of falling snow, fir trees with snow on the sides and a snowdrift at the bottom. Same drawing as on iPhone. ======= */
private fun wr(i: Int, k: Double): Float { var a = sin(i * 12.9898 + k * 78.233) * 43758.5453; a -= kotlin.math.floor(a); return a.toFloat() }
private val BULBS = listOf(Color(0xFFFF4D5A), Color(0xFFFFD36B), Color(0xFF5BE38A), Color(0xFFCFE8FF))
private fun fracF(t: Float, p: Float): Float { val x = (t % p) / p; return if (x < 0) x + 1 else x }

@Composable
private fun winterTime(moving: Boolean): State<Float> {
    val time = remember { mutableFloatStateOf(0f) }
    LaunchedEffect(moving) {
        if (!moving) return@LaunchedEffect
        var last = withFrameMillis { it }
        while (isActive) { delay(33); val now = withFrameMillis { it }; time.floatValue += (now - last) / 1000f; last = now }
    }
    return time
}

@Composable
private fun WinterSky(moving: Boolean, modifier: Modifier) {
    Box(modifier.fillMaxSize()) {
        WinterStill(Modifier.fillMaxSize())      // drawn once: sky, far lights, fir trees, snowdrift, garland wires
        WinterLive(moving, Modifier.fillMaxSize()) // each frame only the light things: stars, bulbs, falling snow
    }
}

@Composable
private fun WinterStill(modifier: Modifier) {
    Canvas(modifier) {
        val w = size.width; val h = size.height; val d = density
        drawRect(Brush.verticalGradient(0f to Color(0xFF020A14), .45f to Color(0xFF05160F), .8f to Color(0xFF0A2617), 1f to Color(0xFF0D3020)))
        val glows = listOf(floatArrayOf(.12f, .30f, .42f) to Color(0x38FFB347), floatArrayOf(.88f, .22f, .38f) to Color(0x2EFF4D5A), floatArrayOf(.70f, .55f, .46f) to Color(0x245BE38A),
            floatArrayOf(.20f, .72f, .40f) to Color(0x2EFFD36B), floatArrayOf(.50f, .12f, .50f) to Color(0x1F8FB8FF))
        glows.forEach { (g, c) ->
            val r = g[2] * max(w, h)
            drawCircle(Brush.radialGradient(listOf(c, Color.Transparent), center = Offset(g[0] * w, g[1] * h), radius = r), r, Offset(g[0] * w, g[1] * h))
        }
        val firs = listOf(floatArrayOf(.02f, .30f, .20f), floatArrayOf(.15f, .20f, .14f), floatArrayOf(.98f, .32f, .21f), floatArrayOf(.85f, .22f, .15f))
        for (f in firs) {
            val cx = f[0] * w; val th = f[1] * h; val tw = f[2] * w; val base = h * .95f
            for (tier in 0 until 4) {
                val k = tier / 4f
                val top = base - th + th * k * .72f; val bot = top + th * .42f; val half = tw * (.28f + .24f * k)
                drawPath(Path().apply { moveTo(cx, top); lineTo(cx + half, bot); lineTo(cx - half, bot); close() },
                    Brush.verticalGradient(listOf(Color(0xFF0E3A24), Color(0xFF052014)), startY = top, endY = bot))
                drawPath(Path().apply { moveTo(cx - half * .92f, bot - 1); quadraticBezierTo(cx - half * .45f, bot - th * .07f, cx, bot - th * .05f); quadraticBezierTo(cx + half * .45f, bot - th * .07f, cx + half * .92f, bot - 1) },
                    Color(0xE6F4F8FF), style = Stroke(width = max(2 * d, tw * .035f), cap = StrokeCap.Round))
            }
        }
        for (row in 0 until 2) {
            val g = garland(row, w, h)
            drawPath(Path().apply { moveTo(g[0], g[1]); quadraticBezierTo(g[2], g[3], g[4], g[1]) }, Color(0xFF1C3A28), style = Stroke(width = 1.6f * d))
        }
        val top = h * .9f
        drawPath(Path().apply {
            moveTo(0f, top + h * .03f)
            cubicTo(w * .1f, top - h * .01f, w * .22f, top + h * .005f, w * .35f, top + h * .035f)
            cubicTo(w * .46f, top, w * .56f, top - h * .005f, w * .68f, top + h * .03f)
            cubicTo(w * .8f, top - h * .012f, w * .9f, top, w, top + h * .02f)
            lineTo(w, h); lineTo(0f, h); close()
        }, Brush.verticalGradient(listOf(Color(0xFFF2F7FF), Color(0xFFC9D8EC)), startY = top, endY = h))
    }
}

/** x0, y0, control x, control y, x1 of a garland wire */
private fun garland(row: Int, w: Float, h: Float): FloatArray {
    val y0 = h * (if (row == 0) -.005f else .06f); val sag = h * (if (row == 0) .075f else .05f)
    val x0 = if (row == 0) -.04f * w else .30f * w; val x1 = if (row == 0) 1.04f * w else 1.06f * w
    return floatArrayOf(x0, y0, (x0 + x1) / 2, y0 + sag * 2, x1)
}

@Composable
private fun WinterLive(moving: Boolean, modifier: Modifier) {
    val time by winterTime(moving)
    Canvas(modifier) {
        val t = time; val w = size.width; val h = size.height; val d = density
        for (i in 0 until 40) {
            val a = .25f + .75f * (.5f + .5f * sin(t * (1.2f + wr(i, 3.0) * 2) + wr(i, 4.0) * 6.28f))
            drawCircle(Color(0xFFEAF3FF).copy(alpha = a), (.6f + wr(i, 5.0) * 1.1f) * d, Offset(wr(i, 1.0) * w, wr(i, 2.0) * h * .5f))
        }
        for (row in 0 until 2) {
            val g = garland(row, w, h)
            val n = if (row == 0) 15 else 9
            for (i in 1 until n) {
                val u = i / n.toFloat(); val k0 = (1 - u) * (1 - u); val k1 = 2 * (1 - u) * u; val k2 = u * u
                val pt = Offset(k0 * g[0] + k1 * g[2] + k2 * g[4], k0 * g[1] + k1 * g[3] + k2 * g[1] + 5 * d)
                val col = BULBS[(i + row) % BULBS.size]
                val tw = .5f + .5f * sin(t * 2.2f + i * 1.7f + row)
                // the glow as a few soft rings (cheaper than a gradient per bulb per frame)
                drawCircle(col.copy(alpha = .10f + .12f * tw), (12 + 6 * tw) * d, pt)
                drawCircle(col.copy(alpha = .16f + .18f * tw), (7 + 3 * tw) * d, pt)
                drawRect(Color(0xFF2C4A36), Offset(pt.x - 1.6f * d, pt.y - 7 * d), Size(3.2f * d, 3 * d))
                drawOval(col.copy(alpha = .7f + .3f * tw), Offset(pt.x - 3.4f * d, pt.y - 4.4f * d), Size(6.8f * d, 8.8f * d))
                drawOval(Color.White.copy(alpha = .8f), Offset(pt.x - 1.6f * d, pt.y - 3.2f * d), Size(2 * d, 2.6f * d))
            }
        }
        val top = h * .9f
        for (i in 0 until 14) {
            val a = max(0f, sin(t * 1.6f + i * 2.3f)); if (a < .6f) continue
            drawCircle(Color.White.copy(alpha = ((a - .6f) * 2.5f).coerceAtMost(1f)), 1.5f * d, Offset(wr(i, 7.0) * w, top + h * .04f + wr(i, 8.0) * h * .05f))
        }
        val layers = listOf(floatArrayOf(28f, 1.2f, .45f, 22f), floatArrayOf(20f, 2.4f, .8f, 14f), floatArrayOf(8f, 4.2f, .75f, 9f))
        layers.forEachIndexed { li, L ->
            for (i in 0 until L[0].toInt()) {
                val k = i + li * 100
                val period = L[3] * (.8f + .4f * wr(k, 9.0))
                val ph = fracF(t + wr(k, 10.0) * period, period)
                val y = -.04f * h + ph * h * 1.08f
                val x = wr(k, 11.0) * w + sin(ph * 9.42f + wr(k, 12.0) * 6.28f) * (10 + 14 * wr(k, 13.0)) * d
                drawCircle(Color.White.copy(alpha = L[2]), L[1] * (.7f + .6f * wr(k, 14.0)) * d, Offset(x, y))
            }
        }
    }
}

/** light snow over the pages (Bron / UNO / Profil) on the New Year theme */
@Composable
fun PageSnow() {
    val time by winterTime(AppLife.resumed)
    Canvas(Modifier.fillMaxSize()) {
        val t = time; val w = size.width; val h = size.height; val d = density
        for (i in 0 until 36) {
            val period = 12 + 10 * wr(i, 21.0)
            val ph = fracF(t + wr(i, 22.0) * period, period)
            val x = wr(i, 24.0) * w + sin(ph * 9.42f + wr(i, 23.0) * 6.28f) * 14 * d
            drawCircle(Color.White.copy(alpha = .35f + .45f * wr(i, 26.0)), (1 + 2.2f * wr(i, 25.0)) * d, Offset(x, -.03f * h + ph * h * 1.06f))
        }
    }
}
