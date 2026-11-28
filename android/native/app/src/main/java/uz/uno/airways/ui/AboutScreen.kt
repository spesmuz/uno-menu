package uz.uno.airways.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import uz.uno.airways.BuildConfig
import uz.uno.airways.R

private const val ADDRESS = "Farg'ona sh., Sohibqiron Temur ko'chasi, 30"
private const val INSTAGRAM = "uno_airways_restaurante"

@Composable
fun AboutScreen() {
    val ctx = LocalContext.current
    fun open(u: String) { try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {} }
    fun call() { try { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$PHONE"))) } catch (_: Exception) {} }
    fun map() = open("geo:0,0?q=" + Uri.encode("UNO Airways Restaurante, $ADDRESS"))
    val shareText = t("share.text")
    fun share() { try { ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, shareText + "\n" + BuildConfig.SITE_URL), "UNO Airways")) } catch (_: Exception) {} }

    Column(Modifier.fillMaxSize().background(C.bg).statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(bottom = 30.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Spacer(Modifier.height(18.dp))
        Image(painterResource(R.drawable.uno_logo), null, Modifier.size(128.dp).clip(RoundedCornerShape(30.dp)))
        Text("UNO Airways", color = C.gold, fontSize = 30.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Serif, modifier = Modifier.padding(top = 10.dp))
        Text(t("about.sub"), color = C.muted, fontSize = 15.sp)
        Spacer(Modifier.height(20.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Action(Icons.Default.Phone, t("about.call"), Modifier.weight(1f)) { call() }
            Action(Icons.Default.Map, t("about.map"), Modifier.weight(1f)) { map() }
            Action(Icons.Default.PhotoCamera, t("about.insta"), Modifier.weight(1f)) { open("https://www.instagram.com/$INSTAGRAM/") }
            Action(Icons.Default.Share, t("about.share"), Modifier.weight(1f)) { share() }
        }
        Spacer(Modifier.height(18.dp))
        GlassCard(pad = 18) {
            Text(t("about.story.t"), color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp)
            Text(t("about.story"), color = C.text.copy(alpha = .88f), fontSize = 16.sp, lineHeight = 24.sp, modifier = Modifier.padding(top = 8.dp))
        }
        Spacer(Modifier.height(14.dp))
        GlassCard(pad = 0) {
            InfoRow(Icons.Default.Place, t("about.address"), ADDRESS) { map() }
            HorizontalDivider(color = C.line)
            InfoRow(Icons.Default.PhoneInTalk, t("about.op"), PHONE_PRETTY) { call() }
            HorizontalDivider(color = C.line)
            InfoRow(Icons.Default.MusicNote, t("about.music"), t("about.music.t"), null)
            HorizontalDivider(color = C.line)
            InfoRow(Icons.Default.Groups, t("about.seats"), t("about.seats.t"), null)
            HorizontalDivider(color = C.line)
            InfoRow(Icons.Default.Celebration, t("about.events"), t("about.events.t"), null)
        }
        Spacer(Modifier.height(18.dp))
        TextButton({ open(BuildConfig.SITE_URL + "privacy.html") }) { Text(t("about.privacy"), color = C.gold, fontSize = 13.sp) }
        Text(t("about.version") + " " + BuildConfig.VERSION_NAME, color = C.muted, fontSize = 12.sp)
    }
}

@Composable
private fun Action(icon: ImageVector, label: String, modifier: Modifier, onClick: () -> Unit) {
    Column(modifier.clip(RoundedCornerShape(18.dp)).background(C.card).clickableNoRipple(onClick).padding(vertical = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(icon, null, tint = C.gold)
        Text(label, color = C.gold, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(top = 6.dp))
    }
}

@Composable
private fun InfoRow(icon: ImageVector, title: String, text: String, onClick: (() -> Unit)?) {
    Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickableNoRipple(onClick) else Modifier).padding(16.dp), verticalAlignment = Alignment.Top) {
        Icon(icon, null, tint = C.gold, modifier = Modifier.size(24.dp))
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = C.text, fontWeight = FontWeight.Bold, fontSize = 15.sp)
            Text(text, color = C.text.copy(alpha = .62f), fontSize = 13.sp, modifier = Modifier.padding(top = 2.dp))
        }
        if (onClick != null) Icon(Icons.Default.ChevronRight, null, tint = C.muted)
    }
}
