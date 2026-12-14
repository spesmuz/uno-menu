package uz.uno.airways.data

import org.json.JSONObject

/** Text in the chosen language with Uzbek as the fallback (same rule as the web menu: field, field_ru, field_en). */
fun JSONObject.loc(field: String, lang: String): String {
    val base = optString(field, "")
    if (lang == "uz") return base
    return optString(field + "_" + lang, "").ifBlank { base }
}

data class Cat(val id: String, val label: String, val labelRu: String, val labelEn: String, val subs: List<Sub> = emptyList(), val alcoFlag: Boolean? = null, val drinkFlag: Boolean? = null) {
    /** in the «Alco» menu, not the food one: the admin's tick (Kategoriyalar), otherwise guessed from the name as on the web */
    val alco: Boolean get() = alcoFlag ?: ALCO_RX.containsMatchIn(listOf(id, label, labelRu, labelEn).joinToString(" ").lowercase())
    /** in the «Ichimliklar» menu (alcohol-free drinks): the admin's 🥤 tick, otherwise guessed from the name as on the web */
    val drink: Boolean get() = !alco && (drinkFlag ?: listOf(id, label, labelRu, labelEn).joinToString(" ").lowercase().split(Regex("[^a-zа-яёʻʼ'’`]+")).any { w ->
        w.isNotEmpty() && DRINK_W.any { p -> if (p.length <= 3) w == p else w.startsWith(p) } })
    /** which guest menu it belongs to: "" food, "alco", "drink" */
    val kind: String get() = if (alco) "alco" else if (drink) "drink" else ""
    fun name(lang: String) = when (lang) { "ru" -> labelRu.ifBlank { label }; "en" -> labelEn.ifBlank { label }; else -> label }
    /** where a dish stands among the sub-sections: their order, a dish with none goes last (as on the web) */
    fun subIdx(sub: String): Int { if (subs.isEmpty()) return 0; val i = if (sub.isBlank()) -1 else subs.indexOfFirst { it.id == sub }; return if (i < 0) 999 else i }
}

val DRINK_W = listOf("ichimlik","napit","напит","drink","beverage","sharbat","juice","сок","sok","soklar","choy","tea","teas","чай","kofe","qahva","coffee","кофе","lemonad","limonad","лимонад","mojito","мохито","smuzi","smoothie","смузи","milkshake","shake","kokteyl","cocktail","коктейл","suv","suvlar","water","вода","воды","kompot","компот","mors","морс","fresh","фреш","cola","kola","кола","gazli","refresh","освеж","tonik","tonic","energetik")
val ALCO_RX = Regex("spirt|alkogol|alcohol|алкогол|спирт|vino|wine|вин|pivo|beer|пив|viski|whisk|виск|konyak|cognac|коньяк|aroq|vodka|водк|likyor|liqueur|ликёр|ликер")

/** a sub-section inside a category, e.g. «Spirtli ichimliklar» → Viskilar, Pivalar (admin panel → Kategoriyalar) */
data class Sub(val id: String, val label: String, val labelRu: String, val labelEn: String) {
    fun name(lang: String) = when (lang) { "ru" -> labelRu.ifBlank { label }; "en" -> labelEn.ifBlank { label }; else -> label }
}

data class Dish(
    val id: String, val raw: JSONObject,
    val price: Long, val cat: String, val order: Int, val sub: String,
    val imgId: String, val videoId: String,
    val weight: String, val time: Int, val kcal: Int, val prot: Int, val fat: Int, val carb: Int, val kcalEst: Boolean,
) {
    fun name(lang: String) = raw.loc("name", lang)
    fun desc(lang: String) = raw.loc("desc", lang)
    fun ingr(lang: String) = raw.loc("ingr", lang)

    companion object {
        fun from(id: String, d: JSONObject) = Dish(
            id = id, raw = d,
            price = d.optDouble("price", 0.0).toLong(), cat = d.optString("cat", ""), order = d.optDouble("order", 0.0).toInt(), sub = d.optString("sub", ""),
            imgId = d.optString("imgId", ""), videoId = d.optString("videoId", ""),
            weight = d.optString("weight", ""), time = d.optDouble("time", 0.0).toInt(), kcal = d.optDouble("kcal", 0.0).toInt(),
            prot = d.optDouble("prot", 0.0).toInt(), fat = d.optDouble("fat", 0.0).toInt(), carb = d.optDouble("carb", 0.0).toInt(),
            kcalEst = d.optBoolean("kcalEst", false),
        )
    }
}

data class Settings(val raw: JSONObject) {
    val name get() = raw.optString("name", "")
    val cats: List<Cat> get() {
        val a = raw.optJSONArray("cats") ?: return emptyList()
        return (0 until a.length()).mapNotNull { i ->
            val c = a.optJSONObject(i) ?: return@mapNotNull null
            val id = c.optString("id"); val l = c.optString("label")
            val sa = c.optJSONArray("subs")
            val subs = if (sa == null) emptyList() else (0 until sa.length()).mapNotNull { j -> sa.optJSONObject(j)?.let { x ->
                if (x.optString("id").isBlank() || x.optString("label").isBlank()) null else Sub(x.optString("id"), x.optString("label"), x.optString("label_ru"), x.optString("label_en")) } }
            val af = if (c.has("alco") && !c.isNull("alco")) c.optBoolean("alco") else null
            val df = if (c.has("drink") && !c.isNull("drink")) c.optBoolean("drink") else null
            if (id.isBlank() || l.isBlank()) null else Cat(id, l, c.optString("label_ru"), c.optString("label_en"), subs, af, df)
        }
    }
    /** service charge %, 15 when not set (as on the web) */
    val service: Int get() {
        val v = raw.opt("service")
        if (v == null || v == JSONObject.NULL || v.toString().isBlank()) return 15
        return (v.toString().toDoubleOrNull() ?: 15.0).toInt().coerceIn(0, 50)
    }
    val callsOn get() = raw.optBoolean("callsOn", false)
    val theme: String get() = raw.optString("theme", "classic").ifBlank { "classic" }
    val grow: JSONObject get() = raw.optJSONObject("grow") ?: JSONObject()
    val bdayOn get() = grow.optBoolean("bdayOn", false)
    val bonusOn get() = grow.optBoolean("bonusOn", false)
    val delivery: JSONObject get() = raw.optJSONObject("delivery") ?: JSONObject()
    val deliveryOn get() = delivery.optBoolean("on", false)
    val deliveryFee get() = delivery.optDouble("fee", 0.0).toLong().coerceAtLeast(0)
    val deliveryMin get() = delivery.optDouble("min", 0.0).toLong().coerceAtLeast(0)
}

data class News(val id: String, val title: String, val text: String, val img: String, val at: Long)
data class Event(val id: String, val title: String, val text: String, val img: String, val date: String, val time: String)
data class Hall(val id: String, val name: String, val text: String, val img: String, val cap: Int)

data class CartLine(val dish: Dish, val qty: Int)
