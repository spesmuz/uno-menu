package uz.uno.airways.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import uz.uno.airways.BuildConfig
import uz.uno.airways.R
import uz.uno.airways.data.Extra
import uz.uno.airways.data.Repo
import java.text.SimpleDateFormat
import java.util.*

const val ADDRESS = "Farg'ona sh., Sohibqiron Temur ko'chasi, 30"
const val INSTAGRAM = "uno_airways_restaurante"

/** UNO tab (renderAbout + aboutExtra): logo, quick actions, story, afisha, halls, contacts */
@Composable
fun AboutScreen() {
    val ctx = LocalContext.current
    val l = LocalLang.current
    val settings by Repo.settings.collectAsState()
    LaunchedEffect(Unit) { Extra.load() }
    val map = "https://www.google.com/maps/search/?api=1&query=" + Uri.encode("UNO Airways Restaurante, $ADDRESS")
    fun open(u: String) { try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {} }
    fun call() { try { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$PHONE")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {} }
    val shareText = t("share.text") + " " + BuildConfig.SITE_URL
    fun share() { try { ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, shareText), "UNO Airways")) } catch (_: Exception) {} }

    WPage {
        Column(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val logoId = settings.raw.optString("logoId")
            val m = Modifier.size(120.dp).shadow(36.dp, RoundedCornerShape(28.dp), ambientColor = C.pGold.copy(alpha = .25f), spotColor = C.pGold.copy(alpha = .25f)).clip(RoundedCornerShape(28.dp))
            if (logoId.isNotBlank()) AsyncImage(Repo.media(logoId), null, m, contentScale = ContentScale.Crop) else Image(painterResource(R.drawable.uno_logo), null, m)
            Text("UNO Airways", Modifier.padding(top = 4.dp), color = C.pGold, fontFamily = FontFamily.Serif, fontWeight = FontWeight.ExtraBold, fontSize = 32.wp())
            Text(t("about.sub"), color = Color.White.copy(alpha = .6f), fontSize = 16.wp(), fontFamily = Manr)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Act(Ic.phone, t("about.call"), Modifier.weight(1f)) { call() }
            Act(Ic.map, t("about.map"), Modifier.weight(1f)) { open(map) }
            Act(Ic.cam, t("about.insta"), Modifier.weight(1f)) { open("https://www.instagram.com/$INSTAGRAM/") }
            Act(Ic.share, t("about.share"), Modifier.weight(1f)) { share() }
        }
        WCard {
            Text(t("about.story.t"), color = C.pGold, fontWeight = FontWeight.Bold, fontSize = 17.wp(), fontFamily = Manr)
            Text(t("about.story"), Modifier.padding(top = 8.dp), color = Color.White.copy(alpha = .88f), fontSize = 16.wp(), lineHeight = 25.wp(), fontFamily = Manr)
        }
        if (Extra.events.isNotEmpty()) {
            WH2("🎶 " + t("ab.events"))
            Extra.events.forEach { e ->
                NewsCard(e.img, e.title(l), e.text(l), top = "📅 " + evDate(e, l), button = t("ab.bookEv")) {
                    val c = Calendar.getInstance(); try { c.time = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).parse(e.date + " " + e.time.ifBlank { "19:00" })!! } catch (_: Exception) {}
                    AppNav.bookMode = 0; AppNav.bookPreAt = c.timeInMillis; AppNav.tab = 1
                }
            }
        }
        if (Extra.halls.isNotEmpty()) {
            WH2("🏛 " + t("ab.halls"))
            Extra.halls.forEach { h -> NewsCard(h.img, h.name(l), h.desc(l), top = if (h.cap > 0) "👥 " + t("ab.cap").replace("%@", h.cap.toString()) else "", topAfterTitle = true) }
            WBtn("💍 " + t("ab.banq"), Modifier.padding(top = 4.dp)) { AppNav.bookMode = 1; AppNav.tab = 1 }
        }
        WCard(pad = 0.dp) {
            WRow(Ic.map, t("about.address"), ADDRESS, true) { open(map) }
            WRow(Ic.phone, t("about.op"), PHONE_PRETTY, false) { call() }
            WRow(Ic.music, t("about.music"), t("about.music.t"), false)
            WRow(Ic.seats, t("about.seats"), t("about.seats.t"), false)
            WRow(Ic.gift, t("about.events"), t("about.events.t"), false)
        }
        Text(t("about.privacy"), Modifier.fillMaxWidth().padding(top = 4.dp).clickable { open(BuildConfig.SITE_URL + "privacy.html") }, color = C.pGold, fontSize = 13.wp(),
            textAlign = TextAlign.Center, textDecoration = TextDecoration.Underline, fontFamily = Manr)
        Text("Android · " + t("about.version") + " " + BuildConfig.VERSION_NAME, Modifier.fillMaxWidth().padding(top = 2.dp), color = Color.White.copy(alpha = .45f), fontSize = 12.wp(),
            textAlign = TextAlign.Center, fontFamily = Manr)
    }
}

private fun evDate(e: Extra.Ev, l: String): String = try {
    val d = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).parse(e.date + " " + e.time.ifBlank { "12:00" })!!
    SimpleDateFormat("EEE, d MMMM", locale(l)).format(d) + if (e.time.isNotBlank()) " · " + e.time else ""
} catch (_: Exception) { e.date + if (e.time.isNotBlank()) " · " + e.time else "" }

@Composable
private fun Act(icon: ImageVector, label: String, modifier: Modifier, onClick: () -> Unit) {
    Column(modifier.clip(RoundedCornerShape(18.dp)).background(C.pageMid).background(wCardBg).border(1.dp, C.wLine, RoundedCornerShape(18.dp)).clickable(onClick = onClick)
        .padding(vertical = 14.dp, horizontal = 4.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(icon, null, tint = C.pGold, modifier = Modifier.size(22.dp))
        AutoText(label, color = C.pGold, fontWeight = FontWeight.SemiBold, size = 12f, minSize = 8.5f, fontFamily = Manr, page = true)
    }
}

/** a picture card (.wnews): wide photo, title, text, small line, optional button */
@Composable
fun NewsCard(img: String, title: String, text: String, top: String = "", bottom: String = "", topAfterTitle: Boolean = false, button: String? = null, onButton: () -> Unit = {}) {
    WCard(pad = 0.dp) {
        if (img.isNotBlank()) AsyncImage(Repo.media(img), null, Modifier.fillMaxWidth().aspectRatio(8.5f / 2.8f).background(Color(0x0FFFFFFF)), contentScale = ContentScale.Crop)
        Column(Modifier.padding(16.dp)) {
            if (top.isNotBlank() && !topAfterTitle) Text(top, Modifier.padding(bottom = 6.dp), color = C.pGold.copy(alpha = .85f), fontSize = 13.wp(), fontWeight = FontWeight.Bold, fontFamily = Manr)
            if (title.isNotBlank()) Text(title, Modifier.padding(bottom = 6.dp), color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 18.wp(), fontFamily = Manr)
            if (top.isNotBlank() && topAfterTitle) Text(top, Modifier.padding(bottom = 6.dp), color = C.pGold.copy(alpha = .85f), fontSize = 13.wp(), fontWeight = FontWeight.Bold, fontFamily = Manr)
            if (text.isNotBlank()) Text(text, color = Color.White.copy(alpha = .82f), fontSize = 15.wp(), lineHeight = 22.wp(), fontFamily = Manr)
            if (bottom.isNotBlank()) Text(bottom, Modifier.padding(top = 8.dp), color = C.pGold.copy(alpha = .85f), fontSize = 12.wp(), fontFamily = Manr)
            if (button != null) WBtn(button, Modifier.padding(top = 12.dp), small = true, onClick = onButton)
        }
    }
}
