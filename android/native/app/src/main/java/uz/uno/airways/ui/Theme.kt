package uz.uno.airways.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import uz.uno.airways.data.Prefs

object C {
    val bg = Color(0xFF0A0908)
    val bg2 = Color(0xFF121318)
    val card = Color(0xFF1B1D22)
    val card2 = Color(0xFF24262C)
    val line = Color(0x24FFFFFF)
    val gold = Color(0xFFE8B04B)
    val gold2 = Color(0xFFF5D08A)
    val text = Color(0xFFF3E7CF)
    val muted = Color(0xFF9A927F)
    val green = Color(0xFF7CE0A6)
    val red = Color(0xFFFF8A80)
    val ink = Color(0xFF1A1306)
}

/** current language for the whole UI (UZ / RU / EN) */
val LocalLang = staticCompositionLocalOf { "uz" }

class LangState { var lang by mutableStateOf(Prefs.lang); fun set(l: String) { lang = l; Prefs.lang = l } }

@Composable
fun t(k: String): String = I18n.t(LocalLang.current, k)

@Composable
fun UnoTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = C.gold, onPrimary = C.ink, background = C.bg, onBackground = C.text,
            surface = C.card, onSurface = C.text, surfaceVariant = C.card2, onSurfaceVariant = C.muted, outline = C.line,
        ),
        content = content,
    )
}

@Composable
fun GoldButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    Button(
        onClick = onClick, enabled = enabled, modifier = modifier.heightIn(min = 50.dp), shape = RoundedCornerShape(16.dp),
        colors = ButtonDefaults.buttonColors(containerColor = C.gold, contentColor = C.ink, disabledContainerColor = C.gold.copy(alpha = .35f), disabledContentColor = C.ink.copy(alpha = .6f)),
    ) { Text(text, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp) }
}

@Composable
fun GhostButton(text: String, modifier: Modifier = Modifier, color: Color = C.text, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, modifier = modifier.heightIn(min = 46.dp), shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, C.line), colors = ButtonDefaults.outlinedButtonColors(contentColor = color)) {
        Text(text, fontWeight = FontWeight.Bold, fontSize = 15.sp)
    }
}

@Composable
fun GlassCard(modifier: Modifier = Modifier, pad: Int = 16, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Brush.verticalGradient(listOf(C.card2, C.card)))
            .border(1.dp, C.line, RoundedCornerShape(22.dp))
            .padding(pad.dp),
        content = content,
    )
}

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(text.uppercase(), modifier = modifier.padding(start = 6.dp, top = 18.dp, bottom = 8.dp), color = C.gold, fontSize = 13.sp,
        fontWeight = FontWeight.ExtraBold, letterSpacing = 2.sp)
}

@Composable
fun Field(value: String, onChange: (String) -> Unit, label: String, modifier: Modifier = Modifier, phone: Boolean = false,
          lines: Int = 1, enabled: Boolean = true) {
    OutlinedTextField(
        value = value, onValueChange = onChange, label = { Text(label) }, enabled = enabled,
        modifier = modifier.fillMaxWidth(), singleLine = lines == 1, minLines = lines, shape = RoundedCornerShape(14.dp),
        keyboardOptions = if (phone) KeyboardOptions(keyboardType = KeyboardType.Phone) else KeyboardOptions.Default,
        colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = C.gold, unfocusedBorderColor = C.line, focusedLabelColor = C.gold,
            cursorColor = C.gold, focusedContainerColor = Color(0x22000000), unfocusedContainerColor = Color(0x22000000)),
        textStyle = TextStyle(fontSize = 16.sp, color = C.text),
    )
}

@Composable
fun UChip(text: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .clip(RoundedCornerShape(50))
            .background(if (selected) C.gold else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text.uppercase(), color = if (selected) C.ink else C.text.copy(alpha = .8f), fontSize = 13.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp) }
}

/** UZ / RU / EN switch */
@Composable
fun LangSwitch(lang: LangState, modifier: Modifier = Modifier) {
    Row(modifier.clip(RoundedCornerShape(50)).background(Color(0x22FFFFFF)).border(1.dp, C.line, RoundedCornerShape(50)).padding(4.dp)) {
        listOf("uz", "ru", "en").forEach { l ->
            Box(Modifier.testTag("lang_$l").clip(RoundedCornerShape(50)).background(if (lang.lang == l) C.gold else Color.Transparent)
                .clickable { lang.set(l) }.padding(horizontal = 12.dp, vertical = 7.dp)) {
                Text(l.uppercase(), color = if (lang.lang == l) C.ink else C.text, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
            }
        }
    }
}

fun dmy(iso: String): String { val p = iso.take(10).split("-"); return if (p.size == 3) "${p[2]}.${p[1]}.${p[0]}" else iso }
