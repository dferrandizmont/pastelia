/* Pastelia web, every page: progressive enhancement only; the pages work the same without this file.
   1. The header gets its hairline and backdrop once the page scrolls.
   2. The language menu (native <details>) closes on Escape, an outside click or when focus leaves it.
   3. Anchor links glide unless the visitor asks for less motion (set from here through the CSSOM).
   No storage and no network. */
(function () {
  "use strict";
  var root = document.documentElement;
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)");
  var glide = function () { root.style.scrollBehavior = reduce.matches ? "auto" : "smooth"; };
  glide();
  if (reduce.addEventListener) reduce.addEventListener("change", glide);

  var header = document.querySelector(".hd");
  if (header) {
    var onScroll = function () { header.classList.toggle("is-stuck", window.scrollY > 8); };
    window.addEventListener("scroll", onScroll, { passive: true });
    onScroll();
  }

  var lang = document.querySelector("[data-lang-switcher]");
  if (lang) {
    document.addEventListener("click", function (event) { if (lang.open && !lang.contains(event.target)) lang.open = false; });
    document.addEventListener("keydown", function (event) {
      if (event.key !== "Escape" || !lang.open) return;
      var inside = lang.contains(document.activeElement);
      lang.open = false;
      if (inside) lang.querySelector("summary").focus();
    });
    lang.addEventListener("focusout", function (event) {
      if (lang.open && event.relatedTarget && !lang.contains(event.relatedTarget)) lang.open = false;
    });
  }

})();
