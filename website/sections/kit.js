/* MergeCue site motion kit: shared by every animated section (features, day, agents, behind).
   One look for cursor, typing and loops across the page. No dependencies, no network.

   MC.loop(stage, scene, { still, threshold })
     Runs `await scene(ctx)` over and over while `stage` is on screen; pauses (aborts) when it leaves and starts the
     scene again from the top when it returns. A scene must reset its own DOM at its start. With reduced motion,
     `still(stage)` renders one static, complete frame instead (falls back to one silent run with no waits).
   ctx.wait(ms)              resolves after ms, rejects with MC.Stop when the loop is paused.
   ctx.type(el, text, opts)  human typing: ~14 chars/s, jitter, pauses after punctuation. opts.cps, opts.caret.
   ctx.stream(el, text, o)   agent output streaming word by word (faster than typing, still readable).
   ctx.cursor                MC.Cursor for this stage (created on first use).
   MC.Cursor: moveTo(target, { ms }), click({ hold }), press(el), show(), hide(). target = element (its centre),
     [x, y] in stage pixels, or { el, x: 0..1, y: 0..1 } for a point inside an element.
   MC.scrollProgress(el)    0 when el's top meets the viewport bottom, 1 when its bottom meets the viewport top.
   MC.onScroll(fn)          rAF-throttled scroll/resize callback, called once immediately.
   MC.h(html)               builds an element from an HTML string (first element). */
(function () {
  "use strict";
  const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches;

  class Stop extends Error { constructor() { super("stopped"); this.name = "MCStop"; } }

  const h = (html) => {
    const t = document.createElement("template");
    t.innerHTML = html.trim();
    return t.content.firstElementChild;
  };

  const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);

  /* ---------- Cursor ---------- */
  class Cursor {
    constructor(stage, ctx) {
      this.stage = stage;
      this.ctx = ctx;
      this.x = stage.clientWidth * 0.72;
      this.y = stage.clientHeight * 0.86;
      this.el = h(`<div class="mc-cursor" aria-hidden="true"><svg viewBox="0 0 28 28" width="22" height="22">
        <path d="M6 3.5v19.2l4.9-4.6 3.1 7.1 3.3-1.4-3.1-7h6.6z" fill="#000" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg></div>`);
      stage.appendChild(this.el);
      this.place();
    }
    place() { this.el.style.transform = `translate(${this.x}px, ${this.y}px)`; }
    point(target) {
      const sr = this.stage.getBoundingClientRect();
      if (Array.isArray(target)) return { x: target[0], y: target[1] };
      const el = target.el || target;
      const r = el.getBoundingClientRect();
      const fx = target.el ? target.x ?? 0.5 : 0.5;
      const fy = target.el ? target.y ?? 0.5 : 0.5;
      // The stage may be scaled with a CSS transform: convert screen pixels back to stage pixels.
      const scale = sr.width / (this.stage.offsetWidth || sr.width) || 1;
      return { x: (r.left - sr.left + r.width * fx) / scale, y: (r.top - sr.top + r.height * fy) / scale };
    }
    show() { this.el.classList.add("on"); }
    hide() { this.el.classList.remove("on"); }
    /** Human-speed move along a slight arc with ease-in-out; duration grows with distance unless given. */
    moveTo(target, { ms } = {}) {
      const to = this.point(target);
      const from = { x: this.x, y: this.y };
      const dist = Math.hypot(to.x - from.x, to.y - from.y);
      const dur = ms ?? Math.min(1300, Math.max(420, 260 + dist * 1.1));
      // Bend perpendicular to the path, like a wrist, not a ruler.
      const bend = Math.min(80, dist * 0.18) * (to.x > from.x ? -1 : 1);
      const mx = (from.x + to.x) / 2 + (to.y - from.y) / (dist || 1) * bend;
      const my = (from.y + to.y) / 2 - (to.x - from.x) / (dist || 1) * bend;
      this.show();
      return new Promise((resolve, reject) => {
        const start = performance.now();
        const step = (now) => {
          if (this.ctx.stopped) return reject(new Stop());
          const t = Math.min(1, (now - start) / dur);
          const e = ease(t);
          const a = 1 - e;
          this.x = a * a * from.x + 2 * a * e * mx + e * e * to.x;
          this.y = a * a * from.y + 2 * a * e * my + e * e * to.y;
          this.place();
          if (t < 1) requestAnimationFrame(step); else resolve();
        };
        requestAnimationFrame(step);
      });
    }
    /** Press: the pointer dips, a ring spreads; `el` (optional) gets .mc-pressed for the button's own press look. */
    async click({ hold = 140, el } = {}) {
      this.el.classList.add("down");
      if (el) el.classList.add("mc-pressed");
      const ring = h(`<span class="mc-ring" aria-hidden="true"></span>`);
      ring.style.transform = `translate(${this.x}px, ${this.y}px)`;
      this.stage.appendChild(ring);
      await this.ctx.wait(hold);
      this.el.classList.remove("down");
      if (el) el.classList.remove("mc-pressed");
      setTimeout(() => ring.remove(), 600);
    }
    async press(el, opts = {}) {
      await this.moveTo(el, opts);
      await this.ctx.wait(opts.dwell ?? 160);
      await this.click({ el, hold: opts.hold });
    }
  }

  /* ---------- Loop ---------- */
  function makeCtx(stage) {
    const ctx = {
      stopped: false,
      stage,
      wait(ms) {
        if (ctx.stopped) return Promise.reject(new Stop());
        if (ctx.instant) return Promise.resolve();
        return new Promise((resolve, reject) => {
          const id = setTimeout(() => { ctx.timers.delete(id); ctx.stopped ? reject(new Stop()) : resolve(); }, ms);
          ctx.timers.set(id, reject);
        });
      },
      timers: new Map(),
      async type(el, text, { cps = 14, caret = true } = {}) {
        el.textContent = "";
        if (caret) el.classList.add("mc-typing");
        for (let i = 0; i < text.length; i++) {
          el.textContent += text[i];
          const c = text[i];
          let d = 1000 / cps * (0.6 + Math.random() * 0.8);
          if (",;:".includes(c)) d += 140;
          if (".!?".includes(c)) d += 320;
          if (c === " " && Math.random() < 0.08) d += 180; // a short think
          await ctx.wait(d);
        }
        if (caret) el.classList.remove("mc-typing");
      },
      async stream(el, text, { wps = 9 } = {}) {
        el.textContent = "";
        const words = text.split(/(\s+)/);
        for (const w of words) {
          el.textContent += w;
          if (w.trim()) await ctx.wait(1000 / wps * (0.7 + Math.random() * 0.6));
        }
      },
      get cursor() {
        if (!ctx._cursor) ctx._cursor = new Cursor(stage, ctx);
        return ctx._cursor;
      },
      stop() {
        ctx.stopped = true;
        for (const [id, reject] of ctx.timers) { clearTimeout(id); reject(new Stop()); }
        ctx.timers.clear();
      },
    };
    return ctx;
  }

  function loop(stage, scene, { still, threshold = 0.3 } = {}) {
    if (!stage) return;
    stage.classList.add("mc-stage");
    if (reduced) {
      if (still) { still(stage); return; }
      const ctx = makeCtx(stage);
      ctx.instant = true;
      scene(ctx).catch(() => {});
      return;
    }
    let ctx = null;
    let cursorEl = null;
    const run = async () => {
      const mine = makeCtx(stage);
      ctx = mine;
      // Keep one cursor element across runs so it doesn't jump back to its start corner.
      if (cursorEl) { mine._cursor = cursorEl; cursorEl.ctx = mine; }
      try {
        for (;;) {
          await scene(mine);
          cursorEl = mine._cursor || cursorEl;
          await mine.wait(400);
        }
      } catch (e) {
        if (!(e instanceof Stop)) console.error(e);
      }
      cursorEl = mine._cursor || cursorEl;
    };
    let onScreen = false;
    const io = new IntersectionObserver((entries) => {
      for (const entry of entries) {
        onScreen = entry.isIntersecting;
        if (onScreen && !ctx && !document.hidden) run();
        else if (!onScreen && ctx) { ctx.stop(); ctx = null; }
      }
    }, { threshold });
    io.observe(stage);
    // Pause in a background tab; resume when the visitor comes back, if the stage is still on screen.
    document.addEventListener("visibilitychange", () => {
      if (document.hidden && ctx) { ctx.stop(); ctx = null; }
      else if (!document.hidden && onScreen && !ctx) run();
    });
  }

  /* ---------- Scroll ---------- */
  const scrollFns = new Set();
  let queued = false;
  const flush = () => { queued = false; for (const fn of scrollFns) fn(); };
  const request = () => { if (!queued) { queued = true; requestAnimationFrame(flush); } };
  addEventListener("scroll", request, { passive: true });
  addEventListener("resize", request);
  function onScroll(fn) { scrollFns.add(fn); fn(); return () => scrollFns.delete(fn); }
  function scrollProgress(el) {
    const r = el.getBoundingClientRect();
    const total = r.height + innerHeight;
    return Math.min(1, Math.max(0, (innerHeight - r.top) / total));
  }

  window.MC = { reduced, Stop, h, ease, loop, Cursor, onScroll, scrollProgress };
})();
