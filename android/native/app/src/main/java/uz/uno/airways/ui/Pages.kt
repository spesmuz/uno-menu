package uz.uno.airways.ui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em

/* ======= the Bron / UNO / Profil pages, styled like the web's .wpage (navy night sky, glass cards, gold buttons) ======= */

const val TABBAR_H = 76      // 62 bar + 8 bottom gap + 6 (webTabsH)

@Composable
fun WPage(scroll: ScrollState = rememberScrollState(), content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to C.pageTop, .55f to C.pageMid, 1f to C.pageBot)).drawBehind {
        drawRect(Brush.radialGradient(listOf(C.glowA, Color.Transparent), center = Offset(size.width * .18f, size.height * .08f), radius = size.width * .8f))
        drawRect(Brush.radialGradient(listOf(C.glowB, Color.Transparent), center = Offset(size.width * .9f, size.height * .16f), radius = size.width * .7f))
    }) {
        if (Th.p.id == "yangiyil") PageSnow()
        Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = (TABBAR_H + 18).dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(Modifier.widthIn(max = 640.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp), content = content)
        }
    }
}

@Composable fun WH1(text: String) = Text(text, Modifier.padding(start = 2.dp, end = 2.dp, top = 6.dp, bottom = 4.dp), color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 32.wp(), lineHeight = 35.wp(), fontFamily = Manr)
@Composable fun WH2(text: String, modifier: Modifier = Modifier) = Text(text.uppercase(), modifier.padding(start = 6.dp, end = 6.dp, top = 10.dp), color = C.pGold.copy(alpha = .92f), fontWeight = FontWeight.ExtraBold, fontSize = 13.wp(), letterSpacing = .09.em, fontFamily = Manr)
@Composable fun WHint(text: String, modifier: Modifier = Modifier) = Text(text, modifier.padding(horizontal = 6.dp), color = Color.White.copy(alpha = .6f), fontSize = 13.wp(), lineHeight = 19.wp(), fontFamily = Manr)

val wCardBg = Brush.linearGradient(0f to Color(0x1AFFFFFF), .5f to Color(0x08FFFFFF), 1f to Color(0x0FFFFFFF), start = Offset.Zero, end = Offset.Infinite)

@Composable
fun WCard(modifier: Modifier = Modifier, pad: Dp = 16.dp, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().shadow(17.dp, RoundedCornerShape(22.dp), ambientColor = Color.Black.copy(alpha = .35f), spotColor = Color.Black.copy(alpha = .35f))
        .clip(RoundedCornerShape(22.dp)).background(C.pageMid).background(wCardBg).border(1.dp, C.wLine, RoundedCornerShape(22.dp)).padding(pad), content = content)
}

@Composable
fun WLabel(text: String) = Text(text, color = Color.White.copy(alpha = .62f), fontWeight = FontWeight.SemiBold, fontSize = 13.wp(), fontFamily = Manr)

@Composable
fun WInput(v: String, onV: (String) -> Unit, modifier: Modifier = Modifier, ph: String = "", lines: Int = 1, kb: KeyboardType = KeyboardType.Text, enabled: Boolean = true) {
    Box(modifier.fillMaxWidth().heightIn(min = if (lines > 1) 70.dp else 46.dp).clip(RoundedCornerShape(13.dp)).background(C.wField).border(1.dp, C.wLine, RoundedCornerShape(13.dp))
        .padding(horizontal = 14.dp, vertical = if (lines > 1) 12.dp else 0.dp), contentAlignment = if (lines > 1) Alignment.TopStart else Alignment.CenterStart) {
        if (v.isEmpty() && ph.isNotEmpty()) Text(ph, color = Color.White.copy(alpha = .45f), fontSize = 16.wp(), fontFamily = Manr)
        BasicTextField(v, onV, enabled = enabled, singleLine = lines == 1, minLines = lines, textStyle = TextStyle(color = Color.White, fontSize = 16.wp(), fontWeight = FontWeight.Medium, fontFamily = Manr),
            keyboardOptions = KeyboardOptions(keyboardType = kb), cursorBrush = SolidColor(C.wGold), modifier = Modifier.fillMaxWidth())
    }
}

@Composable
fun WField(label: String, v: String, onV: (String) -> Unit, ph: String = "", lines: Int = 1, kb: KeyboardType = KeyboardType.Text) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { if (label.isNotEmpty()) WLabel(label); WInput(v, onV, ph = ph, lines = lines, kb = kb) }
}

/** a field that opens a picker (date / time / select): same box as the inputs */
@Composable
fun WPickBox(text: String, modifier: Modifier = Modifier, icon: ImageVector? = null, onClick: () -> Unit) {
    Row(modifier.fillMaxWidth().height(46.dp).clip(RoundedCornerShape(13.dp)).background(C.wField).border(1.dp, C.wLine, RoundedCornerShape(13.dp)).clickable(onClick = onClick)
        .padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f), color = Color.White, fontSize = 16.wp(), fontWeight = FontWeight.Medium, fontFamily = Manr, maxLines = 1)
        Icon(icon ?: Ic.down, null, tint = Color.White.copy(alpha = .8f), modifier = Modifier.size(16.dp))
    }
}

@Composable
fun WSelect(label: String, options: List<String>, sel: Int, onSel: (Int) -> Unit, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        WLabel(label)
        Box {
            WPickBox(options.getOrElse(sel) { "" }) { open = true }
            DropdownMenu(open, { open = false }, Modifier.background(Color(0xFF101830))) {
                options.forEachIndexed { i, o -> DropdownMenuItem(text = { Text(o, color = if (i == sel) C.wGold else Color.White, fontFamily = Manr, fontSize = 15.wp()) }, onClick = { onSel(i); open = false }) }
            }
        }
    }
}

@Composable
fun WBtn(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, ghost: Boolean = false, small: Boolean = false, icon: ImageVector? = null, onClick: () -> Unit) {
    val shape = RoundedCornerShape(15.dp)
    Row(modifier.fillMaxWidth().height(if (small) 44.dp else 50.dp)
        .then(if (!ghost && enabled) Modifier.shadow(12.dp, shape, ambientColor = Color(0x40FFBE46), spotColor = Color(0x40FFBE46)) else Modifier)
        .clip(shape).then(if (ghost) Modifier.background(Color(0x12FFFFFF)).border(1.dp, C.wLine, shape) else Modifier.background(Brush.verticalGradient(listOf(C.wGold1, C.wGold))))
        .then(if (!enabled) Modifier.background(Color(0x73000000)) else Modifier)
        .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        if (icon != null) { Icon(icon, null, tint = if (ghost) C.pGold else C.wDark, modifier = Modifier.size(18.dp)); Spacer(Modifier.width(8.dp)) }
        Text(text, color = if (ghost) C.pGold else C.wDark, fontWeight = FontWeight.ExtraBold, fontSize = (if (small) 15 else 16).wp(), fontFamily = Manr, textAlign = TextAlign.Center, maxLines = 1)
    }
}

@Composable
fun WSwitch(on: Boolean, onChange: (Boolean) -> Unit) {
    val x by androidx.compose.animation.core.animateDpAsState(if (on) 20.dp else 0.dp, label = "sw")
    Box(Modifier.size(50.dp, 30.dp).clip(RoundedCornerShape(15.dp)).background(if (on) Color(0xFF3FBF7F) else Color(0x2EFFFFFF))
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { onChange(!on) }) {
        Box(Modifier.padding(3.dp).offset(x = x).size(24.dp).shadow(2.dp, CircleShape).clip(CircleShape).background(Color.White))
    }
}

/** label + switch row with a thin line above (.wrem) */
@Composable
fun WToggle(label: String, on: Boolean, line: Boolean = true, onChange: (Boolean) -> Unit) {
    Column {
        if (line) Box(Modifier.fillMaxWidth().padding(top = 4.dp).height(1.dp).background(Color(0x14FFFFFF)))
        Row(Modifier.fillMaxWidth().padding(top = 12.dp, start = 2.dp, end = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f), color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.wp(), fontFamily = Manr)
            WSwitch(on, onChange)
        }
    }
}

@Composable
fun WMsg(ok: Boolean, text: String) {
    Text(text, Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(if (ok) Color(0x243FBF7F) else Color(0x24E5544B))
        .border(1.dp, if (ok) Color(0x663FBF7F) else Color(0x73E5544B), RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 12.dp),
        color = if (ok) Color(0xFFBFF0D6) else Color(0xFFFFB3AC), fontWeight = FontWeight.SemiBold, fontSize = 14.wp(), lineHeight = 20.wp(), fontFamily = Manr)
}

@Composable
fun WSeg(items: List<String>, sel: Int, onSel: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color(0x12FFFFFF)).border(1.dp, Color(0x1AFFFFFF), RoundedCornerShape(14.dp)).padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        items.forEachIndexed { i, s ->
            val on = i == sel
            Box(Modifier.weight(1f).height(40.dp).clip(RoundedCornerShape(11.dp)).then(if (on) Modifier.background(Brush.verticalGradient(listOf(C.wGold1, C.wGold))) else Modifier)
                .clickable { onSel(i) }, contentAlignment = Alignment.Center) {
                Text(s, color = if (on) C.wDark else Color.White.copy(alpha = .75f), fontWeight = FontWeight.Bold, fontSize = 14.wp(), fontFamily = Manr, maxLines = 1)
            }
        }
    }
}

/** a list row inside a card (.wlist .it): icon, title, small text, optional chevron */
@Composable
fun WRow(icon: ImageVector?, title: String, sub: String, first: Boolean, trailing: (@Composable () -> Unit)? = null, onClick: (() -> Unit)? = null) {
    Column {
        if (!first) Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0x14FFFFFF)))
        Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(horizontal = 16.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (icon != null) Icon(icon, null, tint = C.pGold, modifier = Modifier.size(22.dp))
            Column(Modifier.weight(1f)) {
                Text(title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.wp(), fontFamily = Manr)
                if (sub.isNotEmpty()) Text(sub, color = Color.White.copy(alpha = .6f), fontSize = 13.wp(), lineHeight = 18.wp(), fontFamily = Manr)
            }
            trailing?.invoke()
        }
    }
}

/* ======= the floating bottom bar (#wtabs): Menyu · Bron · UNO · Profil ======= */
@Composable
fun TabBar(tab: Int, dot: Boolean, modifier: Modifier, onTab: (Int) -> Unit) {
    val land = LocalConfiguration.current.screenWidthDp > LocalConfiguration.current.screenHeightDp
    val items = listOf(Triple("tab.menu", Ic.tMenu, 0), Triple("tab.book", Ic.tBook, 1), Triple("tab.about", Ic.tPlane, 2), Triple("tab.profile", Ic.tUser, 3))
    val shape = RoundedCornerShape(24.dp)
    Row(modifier.then(if (land) Modifier.width(minOf(520, (LocalConfiguration.current.screenWidthDp * .7f).toInt()).dp) else Modifier.fillMaxWidth().padding(horizontal = 10.dp))
        .padding(bottom = if (land) 6.dp else 8.dp).height(if (land) 50.dp else 62.dp)
        .shadow(17.dp, shape, ambientColor = Color.Black.copy(alpha = .5f), spotColor = Color.Black.copy(alpha = .5f)).clip(shape)
        .background(Brush.verticalGradient(listOf(C.barTop, C.barBot))).border(1.dp, Color(0x24FFFFFF), shape).padding(5.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        items.forEach { (k, icon, i) ->
            val on = tab == i
            Box(Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(19.dp)).background(if (on) Color(0x17FFFFFF) else Color.Transparent)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { if (tab != i) Sfx.play("select"); onTab(i) }.testTag("tab_" + k.removePrefix("tab.")),
                contentAlignment = Alignment.Center) {
                val color = if (on) C.pGold else Color.White.copy(alpha = .6f)
                if (land) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    Icon(icon, null, tint = color, modifier = Modifier.size(20.dp)); Text(t(k), color = color, fontWeight = FontWeight.Bold, fontSize = 13.wp(), fontFamily = Manr)
                } else Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Icon(icon, null, tint = color, modifier = Modifier.size(24.dp)); Text(t(k), color = color, fontWeight = FontWeight.Bold, fontSize = 12.wp(), lineHeight = 12.wp(), fontFamily = Manr)
                }
                if (i == 3 && dot && !on) Box(Modifier.align(Alignment.TopCenter).padding(top = 7.dp).offset(x = 14.dp).size(12.dp).clip(CircleShape).background(Color(0xE60A0E1E)).padding(2.dp).clip(CircleShape).background(C.pGold))
            }
        }
    }
}
