/* UNO — xodimlar telefonlari (ofitsiant, oshpaz, tozalik) va admin panel ko'rinishi.
   "glass" — 3-variant: tutunli shisha, UNO qizil rangi, chapda ikonkali menyu (2026-12-10 da joriy qilindi).
   "old"   — eski ko'rinish (tungi ko'k + oltin).
   Eskisiga qaytarish: pastdagi qiymatni "old" qiling va sahifalardagi ui.js?v= raqamini oshiring.
   Faqat bitta telefonda sinash uchun: localStorage.setItem("uno_ui","old") yoki "glass". */
var UNO_UI = "glass";
(function () {
  var u = UNO_UI;
  try { u = localStorage.getItem("uno_ui") || u; } catch (e) {}
  if (u === "glass") document.documentElement.classList.add("ug");
})();
