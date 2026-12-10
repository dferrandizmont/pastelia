/* Pastelia web, home page. Progressive enhancement: without this file the hero shows a still CSS mesh and the hand of
   wallpapers, and the tweak demo shows a real wallpaper.
   1. Mesh: a tiny canvas (about 64 px wide) is painted as a field of soft weighted colour blobs and scaled up by the browser,
      which smooths it into a mesh gradient. Its colours come from the active card's six sampled colours (data-colors).
   2. Hand: every card can be picked (click, Enter or Space) and tints the hero; the active card advances by itself every few
      seconds; "Shuffle" deals seven cards from the pool of real renders.
   3. Tweak demo: softness (blur) and grain (overlay opacity) on a real wallpaper.
   Motion stops when the hero is off screen, the tab is hidden, the visitor prefers reduced motion or presses the shared
   pause button (html.loops-paused). No storage and no network. */
(function () {
  "use strict";
  var root = document.documentElement;
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)");
  var hero = document.querySelector("[data-hero]");
  var canvas = document.querySelector("[data-mesh]");
  var hand = document.querySelector("[data-hand]");
  if (!hero || !canvas || !hand) return;

  /* ---------- colour helpers ---------- */
  function hex(h) {
    var n = parseInt(h.replace("#", ""), 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }
  function parse(list) { return list.trim().split(/\s+/).map(hex); }
  var CREAM = [255, 253, 251];
  /* sRGB <-> OKLab (Björn Ottosson), so the dark version keeps each wallpaper's hue instead of greying it out. */
  function lin(v) { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }
  function gam(v) { v = v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055; return Math.max(0, Math.min(255, v * 255)); }
  function toLab(c) {
    var r = lin(c[0]), g = lin(c[1]), b = lin(c[2]);
    var l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    var m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    var s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s];
  }
  function fromLab(p) {
    var l = Math.pow(p[0] + 0.3963377774 * p[1] + 0.2158037573 * p[2], 3);
    var m = Math.pow(p[0] - 0.1055613458 * p[1] - 0.0638541728 * p[2], 3);
    var s = Math.pow(p[0] - 0.0894841775 * p[1] - 1.2914855480 * p[2], 3);
    return [gam(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            gam(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            gam(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)];
  }
  var WARM = toLab([70, 50, 82]);
  function themed(c) {
    if (window.pasteliaTheme && window.pasteliaTheme() === "dark") {
      /* Dark: same hue, lightness 0.40, about 85 % of the pastel's chroma (capped), then 15 % towards the plum so
         the field belongs to the dark theme's world. Text on it stays above 7:1. */
      var p = toLab(c);
      var chroma = Math.sqrt(p[1] * p[1] + p[2] * p[2]);
      var keep = chroma > 0 ? Math.min(chroma * 0.85, 0.075) / chroma : 0;
      var d = [0.40, p[1] * keep, p[2] * keep];
      return fromLab([d[0] + (WARM[0] - d[0]) * 0.15, d[1] + (WARM[1] - d[1]) * 0.15, d[2] + (WARM[2] - d[2]) * 0.15]);
    }
    /* Light: the colour as the engine drew it, nudged 12 % towards the page cream so text keeps its contrast. */
    return [c[0] + (CREAM[0] - c[0]) * 0.12, c[1] + (CREAM[1] - c[1]) * 0.12, c[2] + (CREAM[2] - c[2]) * 0.12];
  }

  /* ---------- mesh ---------- */
  var ctx = canvas.getContext("2d", { alpha: false });
  if (!ctx) return;
  var W = 64, H = 40, image = null;
  /* Six blobs; base position, drift amplitude and speed (radians per second). Slow on purpose: a full cycle takes ~40-90 s. */
  var BLOBS = [
    { x: 0.12, y: 0.18, ax: 0.10, ay: 0.08, fx: 0.11, fy: 0.07, p: 0.0 },
    { x: 0.86, y: 0.14, ax: 0.08, ay: 0.10, fx: 0.08, fy: 0.12, p: 1.7 },
    { x: 0.52, y: 0.46, ax: 0.16, ay: 0.10, fx: 0.06, fy: 0.09, p: 3.1 },
    { x: 0.10, y: 0.74, ax: 0.09, ay: 0.08, fx: 0.10, fy: 0.08, p: 4.2 },
    { x: 0.88, y: 0.70, ax: 0.10, ay: 0.09, fx: 0.07, fy: 0.11, p: 5.3 },
    { x: 0.48, y: 1.02, ax: 0.14, ay: 0.05, fx: 0.09, fy: 0.06, p: 2.4 }
  ];
  var from = null, to = null, current = null, mixStart = 0, MIX = 1600;

  function size() {
    var rect = hero.getBoundingClientRect();
    var aspect = rect.height > 0 ? rect.width / rect.height : 1.6;
    W = 64;
    H = Math.max(24, Math.min(140, Math.round(W / aspect)));
    if (canvas.width !== W || canvas.height !== H) {
      canvas.width = W;
      canvas.height = H;
      image = ctx.createImageData(W, H);
    }
    if (!image) image = ctx.createImageData(W, H);
  }

  function ease(t) { return t >= 1 ? 1 : 1 - Math.pow(2, -10 * t); }

  function colorsAt(now) {
    if (!from) return to;
    var k = ease((now - mixStart) / MIX);
    if (k >= 1) { from = null; return to; }
    var out = [];
    for (var i = 0; i < to.length; i++) {
      out.push([from[i][0] + (to[i][0] - from[i][0]) * k, from[i][1] + (to[i][1] - from[i][1]) * k, from[i][2] + (to[i][2] - from[i][2]) * k]);
    }
    return out;
  }

  function setPalette(list, instant) {
    var next = parse(list).map(themed);
    if (!to || instant) {
      to = next; from = null;
    } else {
      from = current || to; to = next; mixStart = performance.now();
    }
  }

  /* Drift runs on its own clock, which only advances while the loop runs, so a pause holds the picture exactly.
     Colour changes run on real time, so picking a card while paused still re-tints the hero. */
  var visible = true, raf = 0, clock = 0, lastReal = 0, lastPaint = 0;
  function running() {
    return visible && !document.hidden && !reduce.matches && !root.classList.contains("loops-paused");
  }
  function paint() {
    current = colorsAt(performance.now());
    drawField(current, clock / 1000);
  }
  function frame(now) {
    raf = 0;
    var moving = running();
    if (moving && lastReal) clock += Math.min(now - lastReal, 100);
    lastReal = now;
    /* About 30 fps is plenty for a field this soft. */
    if (now - lastPaint >= 32) { lastPaint = now; paint(); }
    if (moving || from) raf = window.requestAnimationFrame(frame);
    else lastReal = 0;
  }
  function kick() {
    if (!raf) raf = window.requestAnimationFrame(frame);
  }

  function drawField(cols, t) {
    var px = [], py = [], lin = [];
    for (var b = 0; b < BLOBS.length; b++) {
      var s = BLOBS[b];
      px.push(s.x + s.ax * Math.sin(t * s.fx * 6.2831 / 6 + s.p));
      py.push(s.y + s.ay * Math.cos(t * s.fy * 6.2831 / 6 + s.p * 1.3));
      var c = cols[b % cols.length];
      lin.push([c[0] * c[0], c[1] * c[1], c[2] * c[2]]);
    }
    var data = image.data, aspect = W / H, i = 0;
    for (var y = 0; y < H; y++) {
      var v = (y + 0.5) / H;
      for (var x = 0; x < W; x++) {
        var u = (x + 0.5) / W;
        var r = 0, g = 0, bl = 0, sum = 0;
        for (var k = 0; k < px.length; k++) {
          var dx = (u - px[k]) * aspect * 0.62, dy = v - py[k];
          var w = Math.exp(-(dx * dx + dy * dy) * 9.5);
          r += lin[k][0] * w; g += lin[k][1] * w; bl += lin[k][2] * w; sum += w;
        }
        data[i] = Math.sqrt(r / sum);
        data[i + 1] = Math.sqrt(g / sum);
        data[i + 2] = Math.sqrt(bl / sum);
        data[i + 3] = 255;
        i += 4;
      }
    }
    ctx.putImageData(image, 0, 0);
  }

  /* ---------- hand ---------- */
  var cards = Array.prototype.slice.call(hand.querySelectorAll("[data-card]"));
  var pool = Array.prototype.slice.call(document.querySelectorAll(".pool li")).map(function (li) {
    return { src: li.getAttribute("data-src"), colors: li.getAttribute("data-colors"), style: li.getAttribute("data-style-name") };
  });
  var active = Math.max(0, cards.findIndex ? cards.findIndex(function (c) { return c.classList.contains("is-active"); }) : 3);
  var pickLabel = hand.getAttribute("data-pick-label") || "";
  var handStyle = hand.querySelector("[data-hand-style]");

  function setActive(i, instant) {
    active = (i + cards.length) % cards.length;
    cards.forEach(function (card, n) {
      var on = n === active;
      card.classList.toggle("is-active", on);
      card.setAttribute("aria-pressed", on ? "true" : "false");
      /* Roving tabindex: the hand is one tab stop; the arrow keys move between cards. */
      if (!hand.contains(document.activeElement)) card.setAttribute("tabindex", on ? "0" : "-1");
    });
    setPalette(cards[active].getAttribute("data-colors"), instant);
    if (handStyle) handStyle.textContent = cards[active].getAttribute("data-style-name") || "";
    kick();
  }

  cards.forEach(function (card, n) {
    card.setAttribute("role", "button");
    card.setAttribute("tabindex", "-1");
    card.setAttribute("aria-label", pickLabel + " (" + (n + 1) + "/" + cards.length + ")");
    card.addEventListener("click", function () { setActive(n); restartAuto(); });
    card.addEventListener("keydown", function (event) {
      if (event.key === "Enter" || event.key === " ") { event.preventDefault(); setActive(n); restartAuto(); }
      else if (event.key === "ArrowRight" || event.key === "ArrowLeft") {
        event.preventDefault();
        var to = cards[(n + (event.key === "ArrowRight" ? 1 : -1) + cards.length) % cards.length];
        cards.forEach(function (c) { c.setAttribute("tabindex", c === to ? "0" : "-1"); });
        to.focus();
      }
    });
  });

  /* Auto-advance: the hero's colours follow the next card every 6.5 s while the loop runs. */
  var auto = 0;
  function restartAuto() {
    window.clearInterval(auto);
    /* Never while the visitor is pointing at or focused inside the hand: the colours only move on their own when idle. */
    auto = window.setInterval(function () {
      if (running() && !hand.contains(document.activeElement) && !hand.matches(":hover")) setActive(active + 1);
    }, 6500);
  }

  /* Shuffle: deal seven different cards from the pool, preferring ones not on the table. */
  var shuffle = document.querySelector("[data-shuffle]");
  var dealing = false;
  function deal() {
    if (dealing || pool.length < cards.length) return;
    dealing = true;
    var onTable = cards.map(function (c) { return c.querySelector("img").getAttribute("src"); });
    var fresh = pool.filter(function (p) { return onTable.indexOf(p.src) < 0; });
    var rest = pool.filter(function (p) { return onTable.indexOf(p.src) >= 0; });
    function mix(a) { for (var i = a.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)); var x = a[i]; a[i] = a[j]; a[j] = x; } return a; }
    /* Seven different styles whenever the pool allows it: a first pass keeps one card per style, a second fills what is left. */
    var ordered = mix(fresh).concat(mix(rest)), hand7 = [], seen = {};
    ordered.forEach(function (p) { if (hand7.length < cards.length && !seen[p.style]) { seen[p.style] = true; hand7.push(p); } });
    ordered.forEach(function (p) { if (hand7.length < cards.length && hand7.indexOf(p) < 0) hand7.push(p); });
    mix(hand7);
    var calm = reduce.matches || !cards[0].animate;
    var pending = cards.length;
    cards.forEach(function (card, n) {
      var img = card.querySelector("img");
      function swap() {
        img.setAttribute("src", hand7[n].src);
        card.setAttribute("data-colors", hand7[n].colors);
        card.setAttribute("data-style-name", hand7[n].style);
      }
      function done() {
        pending -= 1;
        if (pending === 0) { dealing = false; setActive(Math.floor(cards.length / 2)); restartAuto(); }
      }
      if (calm) { swap(); done(); return; }
      var delay = Math.abs(n - 3) * 45;
      var out = card.animate([{ translate: "0 0", opacity: 1 }, { translate: "0 70%", opacity: 0 }],
        { duration: 320, delay: delay, easing: "cubic-bezier(.5,0,.75,0)", fill: "forwards" });
      out.onfinish = function () {
        swap();
        var back = card.animate([{ translate: "0 70%", opacity: 0 }, { translate: "0 0", opacity: 1 }],
          { duration: 620, delay: 60 + (6 - Math.abs(n - 3)) * 30, easing: "cubic-bezier(.16,1,.3,1)", fill: "forwards" });
        back.onfinish = function () { out.cancel(); back.cancel(); done(); };
      };
    });
  }
  if (shuffle) {
    shuffle.hidden = false;
    shuffle.addEventListener("click", deal);
  }

  /* ---------- lifecycle ---------- */
  size();
  setActive(active, true);
  paint();
  hero.classList.add("has-mesh");
  restartAuto();

  if ("IntersectionObserver" in window) {
    new IntersectionObserver(function (entries) {
      visible = entries[0].isIntersecting;
      if (visible) kick();
    }).observe(hero);
  }
  document.addEventListener("visibilitychange", kick);
  if (reduce.addEventListener) reduce.addEventListener("change", kick);
  new MutationObserver(kick).observe(root, { attributes: true, attributeFilter: ["class"] });
  document.addEventListener("pastelia:theme", function (event) {
    /* Inside a view transition the new snapshot is taken right away, so the mesh is repainted at once in the new theme. */
    var instant = !!(event.detail && event.detail.instant);
    setPalette(cards[active].getAttribute("data-colors"), instant);
    if (instant) paint();
    kick();
  });
  var resizeTimer = 0;
  window.addEventListener("resize", function () {
    window.clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(function () { size(); paint(); }, 120);
  });
  kick();

  /* ---------- tweak demo ---------- */
  var tweak = document.querySelector("[data-tweak]");
  if (tweak) {
    var controls = tweak.querySelector("[data-tweak-controls]");
    var soft = tweak.querySelector("[data-tweak-soft]");
    var grain = tweak.querySelector("[data-tweak-grain]");
    var next = tweak.querySelector("[data-tweak-next]");
    var timg = tweak.querySelector("[data-tweak-img]");
    var tstyle = tweak.querySelector("[data-tweak-style]");
    var which = pool.findIndex ? Math.max(0, pool.findIndex(function (p) { return p.src === timg.getAttribute("src"); })) : 0;
    function update() {
      tweak.style.setProperty("--soft", (soft.value / 100 * 22).toFixed(1) + "px");
      tweak.style.setProperty("--grain", (grain.value / 100 * 0.6).toFixed(3));
      soft.setAttribute("aria-valuetext", soft.value + " %");
      grain.setAttribute("aria-valuetext", grain.value + " %");
    }
    controls.hidden = false;
    tweak.classList.add("is-live");
    soft.addEventListener("input", update);
    grain.addEventListener("input", update);
    next.addEventListener("click", function () {
      which = (which + 5) % pool.length;
      timg.setAttribute("src", pool[which].src);
      if (tstyle) tstyle.textContent = pool[which].style;
    });
    update();
  }
})();
