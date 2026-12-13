package uz.uno.airways.ui

import android.app.Activity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BrightnessLow
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import kotlinx.coroutines.delay
import uz.uno.airways.device.Bright

/** ☀ next to the languages in tablet mode: a slider for the screen brightness (and «Avto» = the tablet's own setting).
 *  Closes by itself a few seconds after the last touch. */
@Composable
fun BrightBtn() {
    val g = LocalGeo.current
    val act = LocalContext.current as? Activity
    var open by remember { mutableStateOf(false) }
    var v by remember { mutableFloatStateOf(.6f) }
    var poke by remember { mutableIntStateOf(0) }
    LaunchedEffect(open, poke) { if (open) { delay(6000); open = false } }
    val h = (if (g.phone) 38 else 42).u()
    Box {
        Box(Modifier.size(h).shadow(12.u(), CircleShape, ambientColor = Color.Black.copy(alpha = .45f)).clip(CircleShape)
            .background(if (open) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else Brush.verticalGradient(listOf(C.chip, C.chip)))
            .border(1.dp, C.chipLine, CircleShape)
            .clickable { v = Bright.current(act); open = !open; poke++ }, contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.LightMode, "Yorug'lik", tint = if (open) Th.p.onText else C.gold, modifier = Modifier.size((if (g.phone) 18 else 20).u()))
        }
        if (open) Popup(alignment = Alignment.BottomEnd, offset = IntOffset(0, -with(LocalDensity.current) { (h * 1.3f).roundToPx() }),
            onDismissRequest = { open = false }, properties = PopupProperties(focusable = false)) {
            Row(Modifier.width(360.u()).shadow(20.u(), RoundedCornerShape(24.u()), ambientColor = Color.Black.copy(alpha = .5f)).clip(RoundedCornerShape(24.u()))
                .background(C.chip.copy(alpha = .97f)).border(1.dp, C.chipLine, RoundedCornerShape(24.u()))
                .padding(horizontal = 14.u(), vertical = 8.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.u())) {
                Icon(Icons.Rounded.BrightnessLow, null, tint = C.tabText, modifier = Modifier.size(18.u()))
                Slider(value = v, onValueChange = { v = it; Bright.set(it); poke++ }, valueRange = .03f..1f, modifier = Modifier.weight(1f),
                    colors = SliderDefaults.colors(thumbColor = C.gold, activeTrackColor = C.gold, inactiveTrackColor = C.chipLine))
                Icon(Icons.Rounded.LightMode, null, tint = C.gold, modifier = Modifier.size(20.u()))
                val auto = Bright.level < 0f
                Box(Modifier.clip(RoundedCornerShape(50)).background(if (auto) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else Brush.verticalGradient(listOf(Color.Transparent, Color.Transparent)))
                    .border(1.dp, C.chipLine, RoundedCornerShape(50)).clickable { Bright.set(-1f); v = Bright.current(act); poke++ }
                    .padding(horizontal = 10.u(), vertical = 6.u())) {
                    Text("Avto", color = if (auto) Th.p.onText else C.tabText, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = 12.fu())
                }
            }
        }
    }
}
