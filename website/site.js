// Small progressive enhancements. The page reads and works fully without this file.
//  1. Copy buttons for the MCP setup commands (hidden until the Clipboard API is available).
//  2. Hero clips: if assets/clips/scene-N.mp4 files exist, they play in order and crossfade, in place of the still
//     desk scene. Paused while the hero is off-screen or the tab is hidden; poster only under reduced motion.
//  3. The hero task replay, once, when its card is visible.
//  4. The terminal's tool calls light up in order once.
//  5. Floating product pieces settle onto their corners when their section scrolls into view.
//  6. Parallax: elements with data-depth drift with scroll relative to their parent (transform only, rAF, passive).
// Under prefers-reduced-motion, 3 to 6 are skipped and everything shows its final state.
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

  // 2. Hero clips
  setupClips();

  function setupClips() {
    var slot = document.querySelector(".desk-clips");
    if (!slot || !window.fetch || location.protocol === "file:") return;
    // On phones a whole window is too small to read: keep the still popover and task card, and save the data.
    if (window.matchMedia("(max-width: 600px)").matches) return;
    var desk = slot.closest(".desk");
    var videos = slot.querySelectorAll("video");
    var bases = (slot.getAttribute("data-clips") || "").split(/\s+/).filter(Boolean);
    if (videos.length < 2 || !bases.length) return;

    Promise.all(bases.map(function (base) {
      return fetch(base + ".mp4", { method: "HEAD" }).then(function (r) { return r.ok ? base : null; }, function () { return null; });
    })).then(function (list) {
      var clips = list.filter(Boolean);
      if (!clips.length) return;

      var index = 0;
      var current = videos[0];
      var next = videos[1];
      var onScreen = true;

      function load(video, base) {
        video.innerHTML = '<source src="' + base + '.webm" type="video/webm"><source src="' + base + '.mp4" type="video/mp4">';
        video.poster = base + ".jpg";
        video.preload = reduce ? "none" : "auto";
        video.load();
      }
      function play() {
        if (reduce || !onScreen || document.hidden) return;
        var p = current.play();
        if (p && p.catch) p.catch(function () {});
      }
      function pause() { current.pause(); }

      load(current, clips[0]);
      current.loop = clips.length === 1;
      current.classList.add("is-on");
      slot.hidden = false;
      desk.classList.add("has-clips");
      if (reduce) return;

      function advance() {
        index = (index + 1) % clips.length;
        load(next, clips[index]);
        var p = next.play();
        if (p && p.catch) p.catch(function () {});
        next.classList.add("is-on");
        current.classList.remove("is-on");
        var previous = current;
        current = next;
        next = previous;
        setTimeout(function () { previous.pause(); }, 650);
      }
      Array.prototype.forEach.call(videos, function (video) {
        video.addEventListener("ended", function () { if (video === current && clips.length > 1) advance(); });
      });

      if (hasIO) {
        new IntersectionObserver(function (entries) {
          onScreen = entries[0].isIntersecting;
          if (onScreen) play(); else pause();
        }).observe(desk);
      }
      document.addEventListener("visibilitychange", function () { if (document.hidden) pause(); else play(); });
      play();
    });
  }

  if (reduce || !hasIO) return;

  // Fire `callback` once when `element` is at least `threshold` visible.
  function once(element, threshold, callback) {
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        // Also fire for media already scrolled past (anchor jumps, restored scroll), so nothing stays hidden above.
        if (entry.isIntersecting || entry.boundingClientRect.bottom < 0) {
          observer.unobserve(entry.target);
          callback(entry.target);
        }
      });
    }, { threshold: threshold, rootMargin: "0px 0px -8% 0px" });
    observer.observe(element);
  }

  // 3. Hero task replay.
  var taskCard = document.querySelector(".task-card");
  if (taskCard) once(taskCard, 0.5, function (target) { target.classList.add("is-playing"); });

  // 4. Terminal tool calls.
  var terminal = document.querySelector("[data-run]");
  if (terminal) {
    terminal.classList.add("is-armed");
    once(terminal, 0.55, function (target) { target.classList.add("is-run"); });
  }

  // 5. Floating pieces: observe the media they sit on, so a piece placed off a corner still triggers.
  document.querySelectorAll(".float-piece").forEach(function (piece) {
    once(piece.parentElement, 0.35, function () {
      setTimeout(function () { piece.classList.add("in"); }, 180);
    });
  });

  // 6. Parallax (wide screens only).
  var layers = Array.prototype.slice.call(document.querySelectorAll("[data-depth]"));
  var wide = window.matchMedia("(min-width: 901px)");
  if (!layers.length) return;
  var ticking = false;

  var pending = Array.prototype.slice.call(document.querySelectorAll(".float-piece"));

  function render() {
    ticking = false;
    var vh = window.innerHeight;
    // Pieces whose media was jumped past without ever intersecting (fast scroll, anchors) settle in too.
    pending = pending.filter(function (piece) {
      if (piece.classList.contains("in")) return false;
      if (piece.parentElement.getBoundingClientRect().top < vh * 0.65) { piece.classList.add("in"); return false; }
      return true;
    });
    layers.forEach(function (layer) {
      if (!wide.matches) { layer.style.transform = ""; return; }
      // Measure the parent: the layer's own transform must not feed back into its position.
      var rect = layer.parentElement.getBoundingClientRect();
      if (rect.bottom < -vh || rect.top > 2 * vh) return;
      var offset = rect.top + rect.height / 2 - vh / 2;
      var depth = parseFloat(layer.getAttribute("data-depth")) || 0;
      layer.style.transform = "translate3d(0," + (offset * depth).toFixed(1) + "px,0)";
    });
  }
  function request() {
    if (!ticking) {
      ticking = true;
      window.requestAnimationFrame(render);
    }
  }
  window.addEventListener("scroll", request, { passive: true });
  window.addEventListener("resize", request, { passive: true });
  render();
})();
