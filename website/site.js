// Small progressive enhancements. The page reads and works fully without this file.
//  1. Copy buttons for the MCP setup commands (hidden until the Clipboard API is available).
//  2. Hero parallax: the window, popover and task card drift at different depths (transform only, rAF, passive).
//  3. One-time reveals as sections scroll into view, and the hero task replay when its card is visible.
//  4. The terminal's tool calls light up in order once.
// Under prefers-reduced-motion, 2 to 4 are skipped and everything shows its final state.
(function () {
  "use strict";

  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var hasIO = "IntersectionObserver" in window;

  // 1. Copy buttons
  var status = document.querySelector("[data-copy-status]");
  if (navigator.clipboard && window.isSecureContext !== false) {
    document.querySelectorAll("[data-copy]").forEach(function (button) {
      var source = document.getElementById(button.getAttribute("data-copy"));
      if (!source) return;
      button.hidden = false;
      button.addEventListener("click", function () {
        navigator.clipboard.writeText(source.textContent.trim()).then(function () {
          button.textContent = "Copied";
          button.classList.add("done");
          if (status) status.textContent = "Command copied to the clipboard.";
          setTimeout(function () {
            button.textContent = "Copy";
            button.classList.remove("done");
          }, 1800);
        }, function () {
          var range = document.createRange();
          range.selectNodeContents(source);
          var selection = window.getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
          button.textContent = "Press \u2318C";
        });
      });
    });
  }

  if (reduce || !hasIO) return;

  // Fire `callback` once when `element` is at least `threshold` visible.
  function once(element, threshold, callback) {
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          observer.unobserve(entry.target);
          callback(entry.target);
        }
      });
    }, { threshold: threshold, rootMargin: "0px 0px -6% 0px" });
    observer.observe(element);
  }

  // 3a. Reveals, staggered within a shared parent.
  var revealables = document.querySelectorAll("[data-reveal]");
  revealables.forEach(function (element) {
    var siblings = element.parentElement ? element.parentElement.querySelectorAll(":scope > [data-reveal]") : [];
    var index = Array.prototype.indexOf.call(siblings, element);
    if (index > 0) element.style.setProperty("--reveal-delay", Math.min(index, 5) * 0.07 + "s");
    once(element, 0.12, function (target) { target.classList.add("is-in"); });
  });
  document.documentElement.classList.add("reveal-ready");

  // 3b. Hero task replay.
  var taskCard = document.querySelector(".task-card");
  if (taskCard) once(taskCard, 0.5, function (target) { target.classList.add("is-playing"); });

  // 4. Terminal tool calls.
  var terminal = document.querySelector("[data-run]");
  if (terminal) {
    terminal.classList.add("is-armed");
    once(terminal, 0.55, function (target) { target.classList.add("is-run"); });
  }

  // 2. Parallax on the hero stage (wide screens only).
  var stage = document.querySelector(".stage");
  var layers = stage ? Array.prototype.slice.call(stage.querySelectorAll("[data-depth]")) : [];
  var wide = window.matchMedia("(min-width: 901px)");
  if (!stage || !layers.length) return;

  var ticking = false;
  var visible = true;

  function render() {
    ticking = false;
    if (!wide.matches) {
      layers.forEach(function (layer) { layer.style.transform = ""; });
      return;
    }
    var rect = stage.getBoundingClientRect();
    // 0 when the stage's centre sits at the viewport centre; negative above, positive below.
    var offset = rect.top + rect.height / 2 - window.innerHeight / 2;
    layers.forEach(function (layer) {
      var depth = parseFloat(layer.getAttribute("data-depth")) || 0;
      layer.style.transform = "translate3d(0," + (offset * depth).toFixed(1) + "px,0)";
    });
  }

  function request() {
    if (!ticking && visible) {
      ticking = true;
      window.requestAnimationFrame(render);
    }
  }

  new IntersectionObserver(function (entries) {
    visible = entries[0].isIntersecting;
    if (visible) request();
  }).observe(stage);

  window.addEventListener("scroll", request, { passive: true });
  window.addEventListener("resize", request, { passive: true });
  render();
})();
