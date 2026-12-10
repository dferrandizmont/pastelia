/* Pastelia web: light and dark theme.
   Loaded synchronously in <head>, so a stored choice is on <html> before the first paint. Without a stored choice nothing is
   set and the CSS follows prefers-color-scheme. The only storage is localStorage (no cookies), inside try/catch because it
   can be blocked. The toggle button stays hidden until this script shows it. Every change fires "pastelia:theme" on
   document so the hero mesh can re-tint itself. */
(function () {
  "use strict";
  var KEY = "pastelia-theme";
  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  var reduce = window.matchMedia ? window.matchMedia("(prefers-reduced-motion: reduce)") : null;

  function read() {
    try {
      var value = window.localStorage.getItem(KEY);
      return value === "light" || value === "dark" ? value : null;
    } catch (e) {
      return null;
    }
  }
  function write(value) {
    try {
      window.localStorage.setItem(KEY, value);
    } catch (e) { /* storage blocked: the choice still applies to this page */ }
  }
  function apply(value) {
    if (value) root.setAttribute("data-theme", value);
    else root.removeAttribute("data-theme");
  }
  function effective() {
    return root.getAttribute("data-theme") || (media && media.matches ? "dark" : "light");
  }
  function announce(instant) {
    var detail = { theme: effective(), instant: !!instant };
    var event;
    try {
      event = new CustomEvent("pastelia:theme", { detail: detail });
    } catch (e) {
      event = document.createEvent("CustomEvent");
      event.initCustomEvent("pastelia:theme", false, false, detail);
    }
    document.dispatchEvent(event);
  }

  apply(read());
  window.pasteliaTheme = effective;

  function init() {
    var button = document.querySelector("[data-theme-toggle]");
    function sync() {
      if (button) button.setAttribute("aria-pressed", effective() === "dark" ? "true" : "false");
    }
    if (button) {
      button.hidden = false;
      sync();
      var fade;
      button.addEventListener("click", function () {
        var next = effective() === "dark" ? "light" : "dark";
        var calm = reduce && reduce.matches;
        function change(instant) {
          apply(next);
          write(next);
          sync();
          announce(instant);
        }
        /* With View Transitions the new theme opens as a circle from the button; otherwise the colours cross-fade for
           ~600 ms (styles.css transitions them while .theme-anim is on). Nothing moves when less motion is asked for. */
        if (!calm && document.startViewTransition) {
          var box = button.getBoundingClientRect();
          root.style.setProperty("--vt-x", Math.round(box.left + box.width / 2) + "px");
          root.style.setProperty("--vt-y", Math.round(box.top + box.height / 2) + "px");
          document.startViewTransition(function () { change(true); });
          return;
        }
        if (!calm) {
          root.classList.add("theme-anim");
          window.clearTimeout(fade);
          fade = window.setTimeout(function () { root.classList.remove("theme-anim"); }, 650);
        }
        change(false);
      });
    }
    if (media) {
      var onMedia = function () { sync(); if (!root.getAttribute("data-theme")) announce(); };
      if (media.addEventListener) media.addEventListener("change", onMedia);
      else if (media.addListener) media.addListener(onMedia);
    }
    window.addEventListener("storage", function (event) {
      if (event.key === KEY) { apply(read()); sync(); announce(); }
    });
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})();
