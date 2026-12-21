/* Behind the scenes ("Signal Gravity"). Owned by the behind section agent.

   Two canvases, both drawn as pure functions of a clock so any moment can be rendered exactly:
   - .bh-horizon: a planet horizon lit in the brand gradient. Signals fall into it, noise drifts away, a cue pulses at
     its apex. Scrolling raises the horizon (a sunrise) and lowers it again when scrolling back up.
   - .bh-orbit: MergeCue as a star. Remote providers (GitHub, GitLab, Bitbucket) orbit far out, local agents
     (Claude Code, Codex) close in, and "your Mac" is the boundary between them. Five tabs morph the same system:
     Sync (top-down tilt, per-account cadence), Signal (a gravity well), Handoff, Review and Approve, locally.
   Runs only while on screen and the page is visible (one shared requestAnimationFrame), DPR-aware, and draws one
   still frame per tab under prefers-reduced-motion.
   Debug seek (no animation, exact frame): ?behind=<tab 1-5>:<ms>  or  ?behind=title:<ms>[:<scroll progress 0-1>];
   ?behind=still shows the reduced-motion stills. */
(function () {
  "use strict";
  const root = document.getElementById("behind");
  if (!root) return;
  const param = new URLSearchParams(location.search).get("behind");
  // ?behind=still renders exactly what prefers-reduced-motion gets.
  const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches || param === "still";
  const seek = (() => {
    const v = param;
    if (!v || v === "still") return null;
    const [a, b, c] = v.split(":");
    return { tab: a === "title" ? -1 : Math.max(1, Math.min(5, +a || 1)) - 1, ms: +b || 0, p: c === undefined ? null : +c };
  })();
  const isStatic = reduced || !!seek;

  /* ---------- Small math ---------- */
  const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
  const lerp = (a, b, t) => a + (b - a) * t;
  const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
  const easeOut = (t) => 1 - Math.pow(1 - t, 3);
  const win = (t, a, b) => clamp01((t - a) / (b - a));
  const env = (t, a, b, f = 320) => Math.min(win(t, a, a + f), 1 - win(t, b - f, b));
  const hash = (n) => {
    let x = Math.imul((n | 0) ^ 0x9e3779b9, 0x85ebca6b);
    x ^= x >>> 13; x = Math.imul(x, 0xc2b2ae35); x ^= x >>> 16;
    return (x >>> 0) / 4294967296;
  };
  const TAU = Math.PI * 2;

  const COL = {
    cyan: "56,200,245", blue: "59,130,246", violet: "139,92,246", acc: "76,141,255", needs: "240,80,110",
    vio: "155,123,250", mint: "63,230,180", wait: "245,181,68", white: "236,241,252", gray: "170,180,200",
  };
  const rgba = (c, a) => `rgba(${COL[c] || c},${a})`;
  const UI = '-apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif';
  const MONO = 'ui-monospace, "SF Mono", SFMono-Regular, Menlo, monospace';

  /* Brand marks (Simple Icons, CC0; the same data as BrandMarks.swift and demo/icons.js), 24 x 24 grid. */
  const MARK = {
    github: "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12",
    gitlab: "m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z",
    bitbucket: "M.778 1.213a.768.768 0 00-.768.892l3.263 19.81c.084.5.515.868 1.022.873H19.95a.772.772 0 00.77-.646l3.27-20.03a.768.768 0 00-.768-.891zM14.52 15.53H9.522L8.17 8.466h7.561z",
    claude: "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z",
    openai: "M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z",
  };
  const PATHS = {};
  const markPath = (k) => PATHS[k] || (PATHS[k] = new Path2D(MARK[k]));

  /* ---------- Canvas surfaces and the shared frame loop ---------- */
  function surface(canvas, onResize) {
    const s = { canvas, ctx: canvas.getContext("2d"), w: 0, h: 0, dpr: 1 };
    const fit = () => {
      const r = canvas.getBoundingClientRect();
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      const w = Math.max(1, Math.round(r.width)), h = Math.max(1, Math.round(r.height));
      if (w === s.w && h === s.h && dpr === s.dpr) return;
      Object.assign(s, { w, h, dpr });
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
      onResize && onResize();
      if (isStatic || !running) s.scene && s.scene.render();
    };
    s.fit = fit;
    new ResizeObserver(fit).observe(canvas);
    return s;
  }

  const scenes = [];
  let raf = 0, last = 0, running = false;
  function tick(now) {
    raf = 0;
    const dt = last ? Math.min(48, now - last) : 16;
    last = now;
    let any = false;
    for (const sc of scenes) if (sc.visible) { sc.advance(dt); sc.render(); any = true; }
    running = any && !document.hidden;
    if (running) raf = requestAnimationFrame(tick); else last = 0;
  }
  function wake() {
    if (isStatic || raf || document.hidden || !scenes.some((s) => s.visible)) return;
    last = 0; running = true;
    raf = requestAnimationFrame(tick);
  }
  document.addEventListener("visibilitychange", wake);
  function watch(sc, el) {
    scenes.push(sc);
    new IntersectionObserver((entries) => {
      for (const e of entries) sc.visible = e.isIntersecting;
      if (sc.visible) { if (isStatic) sc.render(); else wake(); }
    }, { rootMargin: "80px 0px" }).observe(el);
  }

  /* Text with a dark halo so it reads over thin lines. */
  function label(ctx, text, x, y, { size = 11, font = MONO, weight = 500, color = rgba("white", 0.62), align = "left", alpha = 1, dot } = {}) {
    if (alpha <= 0.01) return;
    ctx.save();
    ctx.globalAlpha *= alpha;
    ctx.font = `${weight} ${size}px ${font}`;
    ctx.textAlign = "left";
    ctx.textBaseline = "middle";
    // Lay out as one run (dot + text) and keep it inside the canvas.
    const tw = ctx.measureText(text).width, total = tw + (dot ? 11 : 0);
    const W = ctx.canvas.width / (ctx.getTransform().a || 1);
    let L = align === "center" ? x - total / 2 : align === "right" ? x - total : x;
    L = Math.max(4, Math.min(W - total - 4, L));
    if (dot) { ctx.fillStyle = dot; ctx.beginPath(); ctx.arc(L + 3, y, 3, 0, TAU); ctx.fill(); }
    const tx = L + (dot ? 11 : 0);
    ctx.lineJoin = "round";
    ctx.strokeStyle = "rgba(6,9,18,0.88)";
    ctx.lineWidth = 4;
    ctx.strokeText(text, tx, y);
    ctx.fillStyle = color;
    ctx.fillText(text, tx, y);
    ctx.restore();
  }

  function pill(ctx, text, x, y, { alpha = 1, press = 0 } = {}) {
    if (alpha <= 0.01) return;
    ctx.save();
    ctx.globalAlpha *= alpha;
    ctx.font = `600 12px ${UI}`;
    const w = ctx.measureText(text).width + 26, h = 26, s = 1 - press * 0.05;
    ctx.translate(x, y); ctx.scale(s, s);
    const g = ctx.createLinearGradient(-w / 2, 0, w / 2, 0);
    g.addColorStop(0, "#087ea3"); g.addColorStop(0.5, "#1b6df5"); g.addColorStop(1, "#8452f5");
    ctx.shadowColor = "rgba(59,130,246,0.55)"; ctx.shadowBlur = 18; ctx.shadowOffsetY = 4;
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.roundRect(-w / 2, -h / 2, w, h, h / 2); ctx.fill();
    ctx.shadowColor = "transparent";
    ctx.fillStyle = "#fff"; ctx.textAlign = "center"; ctx.textBaseline = "middle";
    ctx.fillText(text, 0, 0.5);
    ctx.restore();
  }

  function ring(ctx, x, y, r, color, a, w = 1) {
    if (a <= 0.01) return;
    ctx.strokeStyle = rgba(color, a); ctx.lineWidth = w;
    ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.stroke();
  }
  function glow(ctx, x, y, r, color, a) {
    if (a <= 0.01) return;
    const g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, rgba(color, a)); g.addColorStop(0.35, rgba(color, a * 0.35)); g.addColorStop(1, rgba(color, 0));
    ctx.fillStyle = g;
    ctx.fillRect(x - r, y - r, r * 2, r * 2);
  }

  /* =====================================================================================================
     1. Title horizon
     ===================================================================================================== */
  const titleEl = root.querySelector(".bh-title");
  const titleCopy = root.querySelector(".bh-title-copy");
  const horizon = root.querySelector(".bh-horizon");
  if (horizon && titleEl) {
    const sc = { visible: false, clock: seek && seek.tab === -1 ? seek.ms : 2600 };
    let layer = null, geo = null;
    const S = surface(horizon, () => { layer = null; });
    S.scene = sc;

    const build = () => {
      const { w, h, dpr } = S;
      const R = Math.max(w * 1.08, 820);
      // Below the copy whatever the width (layout box, so the scroll lift doesn't feed back).
      const copyBottom = titleCopy.offsetTop + titleCopy.offsetHeight;
      const apex = Math.min(h - 90, Math.max(h * (w < 620 ? 0.66 : 0.69), copyBottom + 104));
      geo = { w, h, R, cx: w / 2, apex, cy: apex + R };
      layer = document.createElement("canvas");
      layer.width = Math.round(w * dpr); layer.height = Math.round(h * dpr);
      const c = layer.getContext("2d");
      c.scale(dpr, dpr);
      const { cx, cy } = geo;
      // Hairline texture above the horizon, densest near it (Attio's restraint, our blue).
      const tex = c.createLinearGradient(0, 0, 0, geo.apex + 40);
      tex.addColorStop(0, "rgba(140,170,255,0)"); tex.addColorStop(1, "rgba(140,170,255,0.9)");
      c.fillStyle = tex;
      for (let x = 0, i = 0; x < w; x += 6, i++) { c.globalAlpha = 0.012 + hash(i + 7) * 0.035; c.fillRect(x, 0, 1, geo.apex + 40); }
      // A few stars.
      for (let i = 0; i < 90; i++) {
        c.globalAlpha = 0.12 + hash(i * 13) * 0.5;
        c.fillStyle = "#dfe8ff";
        c.beginPath(); c.arc(hash(i * 3 + 1) * w, hash(i * 5 + 2) * geo.apex * 0.95, 0.4 + hash(i * 7) * 0.8, 0, TAU); c.fill();
      }
      c.globalAlpha = 1;
      // Planet body hides the texture; a faint inner rim light.
      c.fillStyle = "#060912";
      c.beginPath(); c.arc(cx, cy, R, 0, TAU); c.fill();
      // Atmosphere: a white glow tinted with the brand gradient, brighter at the flanks than at the apex.
      const at = document.createElement("canvas");
      at.width = layer.width; at.height = layer.height;
      const a = at.getContext("2d");
      a.scale(dpr, dpr);
      const halo = a.createRadialGradient(cx, cy, R - 70, cx, cy, R + 190);
      halo.addColorStop(0, "rgba(255,255,255,0)");
      halo.addColorStop(0.2, "rgba(255,255,255,0.16)");
      halo.addColorStop(0.268, "rgba(255,255,255,0.75)");
      halo.addColorStop(0.3, "rgba(255,255,255,0.4)");
      halo.addColorStop(0.45, "rgba(255,255,255,0.12)");
      halo.addColorStop(1, "rgba(255,255,255,0)");
      a.fillStyle = halo; a.fillRect(0, 0, w, h);
      a.globalCompositeOperation = "source-in";
      const tint = a.createLinearGradient(cx - w * 0.5, 0, cx + w * 0.5, 0);
      tint.addColorStop(0, "#38c8f5"); tint.addColorStop(0.5, "#3b82f6"); tint.addColorStop(1, "#8b5cf6");
      a.fillStyle = tint; a.fillRect(0, 0, w, h);
      a.globalCompositeOperation = "destination-in";
      const prof = a.createLinearGradient(0, 0, w, 0);
      prof.addColorStop(0, "rgba(0,0,0,0.75)"); prof.addColorStop(0.25, "rgba(0,0,0,1)");
      prof.addColorStop(0.5, "rgba(0,0,0,0.5)"); prof.addColorStop(0.75, "rgba(0,0,0,1)"); prof.addColorStop(1, "rgba(0,0,0,0.75)");
      a.fillStyle = prof; a.fillRect(0, 0, w, h);
      c.globalCompositeOperation = "lighter";
      c.drawImage(at, 0, 0, w, h);
      c.globalCompositeOperation = "source-over";
      // The crisp rim.
      const rim = c.createLinearGradient(cx - w * 0.5, 0, cx + w * 0.5, 0);
      rim.addColorStop(0, "rgba(120,220,255,0.95)"); rim.addColorStop(0.5, "rgba(150,185,255,0.75)"); rim.addColorStop(1, "rgba(185,150,255,0.95)");
      c.strokeStyle = rim; c.lineWidth = 1.25;
      c.beginPath(); c.arc(cx, cy, R, Math.PI, TAU); c.stroke();
    };

    const rimY = (x) => geo.cy - Math.sqrt(Math.max(0, geo.R * geo.R - (x - geo.cx) * (x - geo.cx)));

    // Falling signals: deterministic in time, so any frame can be drawn exactly.
    const PERIOD = 360, LIFE = 3000;
    const SIG = ["cyan", "blue", "violet", "acc", "needs", "cyan", "vio"];
    function particle(i, t, dy) {
      const t0 = i * PERIOD + hash(i) * 260;
      const s = (t - t0) / LIFE;
      if (s < 0 || s > 1.25) return;
      const { w, h, cx } = geo;
      const side = hash(i * 3 + 1) < 0.5 ? -1 : 1;
      const x0 = cx + side * w * (0.24 + hash(i * 5 + 2) * 0.26);
      const y0 = h * (0.06 + hash(i * 7 + 3) * 0.4);
      const noise = hash(i * 11 + 4) < 0.36;
      const c = S.ctx;
      if (noise) {
        // Noise sinks a little, then curls away and fades before it ever reaches the horizon.
        if (s > 1) return;
        const pos = (u) => [x0 + side * (u * u * w * 0.16), y0 + Math.sin(u * 2.2) * 70 + dy * 0.4];
        const a = Math.sin(Math.PI * Math.min(1, s)) * 0.32;
        trail(c, pos, s, rgba("gray", a), 1.2);
        return;
      }
      const xt = cx + (x0 - cx) * 0.3;
      const yt = rimY(xt) + dy;
      const col = SIG[Math.floor(hash(i * 13 + 5) * SIG.length)];
      if (s <= 1) {
        // Falls first, then bends toward the apex as it nears the horizon: gravity, and clear of the copy.
        const pos = (u) => [lerp(x0, xt, Math.pow(u, 2.6)), lerp(y0 + dy * 0.4, yt, 1 - Math.pow(1 - u, 1.6))];
        const a = Math.min(1, s * 4) * 0.9;
        trail(c, pos, s, rgba(col, a), 1.6);
      } else {
        const f = 1 - (s - 1) / 0.25;
        c.globalCompositeOperation = "lighter";
        glow(c, xt, yt, 22, col, 0.55 * f);
        c.globalCompositeOperation = "source-over";
      }
    }
    function trail(c, pos, s, color, r) {
      const head = pos(Math.min(1, s));
      const tail = pos(Math.max(0, s - 0.1));
      const g = c.createLinearGradient(tail[0], tail[1], head[0], head[1]);
      g.addColorStop(0, color.replace(/[\d.]+\)$/, "0)")); g.addColorStop(1, color);
      c.strokeStyle = g; c.lineWidth = r; c.lineCap = "round";
      c.beginPath();
      for (let k = 0; k <= 8; k++) { const p = pos(Math.max(0, s - 0.1 + 0.1 * k / 8)); k ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1]); }
      c.stroke();
      c.fillStyle = color;
      c.beginPath(); c.arc(head[0], head[1], r * 0.9, 0, TAU); c.fill();
    }

    sc.advance = (dt) => { sc.clock += dt; };
    sc.render = () => {
      const { ctx: c, w, h, dpr } = S;
      if (!w) return;
      if (!layer) build();
      const p = seek && seek.tab === -1 && seek.p !== null ? seek.p : progress(titleEl);
      // Sunrise: the horizon rises as the section scrolls up, and sinks again on the way back.
      const rise = ease(win(p, 0.12, 0.58));
      const dy = lerp(90, -36, rise);
      titleCopy.style.setProperty("--bh-lift", `${lerp(26, -10, rise).toFixed(1)}px`);
      titleCopy.style.opacity = (0.35 + 0.65 * ease(win(p, 0.08, 0.36))).toFixed(3);
      c.setTransform(dpr, 0, 0, dpr, 0, 0);
      c.clearRect(0, 0, w, h);
      c.globalAlpha = 0.55 + 0.45 * rise;
      c.drawImage(layer, 0, dy, w, h);
      c.globalAlpha = 1;
      const t = sc.clock;
      // A light that travels slowly along the rim.
      const { cx, cy, R } = geo;
      const phi = -Math.PI / 2 + Math.sin(t * 0.00016) * 0.42;
      const hx = cx + R * Math.cos(phi), hy = cy + dy + R * Math.sin(phi);
      c.globalCompositeOperation = "lighter";
      glow(c, hx, hy, 120, "acc", 0.16 * (0.6 + 0.4 * rise));
      c.lineCap = "round";
      for (const [lw, a] of [[7, 0.05], [3, 0.12], [1.4, 0.5]]) {
        c.strokeStyle = rgba("white", a); c.lineWidth = lw;
        c.beginPath(); c.arc(cx, cy + dy, R, phi - 0.06, phi + 0.06); c.stroke();
      }
      c.globalCompositeOperation = "source-over";
      // Signals and noise.
      const first = Math.max(0, Math.floor((t - LIFE * 1.3) / PERIOD) - 1), lastI = Math.floor(t / PERIOD) + 1;
      for (let i = first; i <= lastI; i++) particle(i, t, dy);
      // The cue at the apex: pulses, then launches a thin line upward (to your agent).
      const ax = cx, ay = geo.apex + dy - 2;
      const cyc = t % 3600, k = cyc / 3600;
      c.globalCompositeOperation = "lighter";
      glow(c, ax, ay, 46, "acc", 0.45 + 0.25 * Math.sin(t * 0.004));
      ring(c, ax, ay, 6 + easeOut(win(cyc, 0, 1400)) * 46, "white", 0.4 * (1 - win(cyc, 0, 1400)));
      const up = easeOut(win(cyc, 500, 1700)), fade = 1 - win(cyc, 1900, 3000);
      if (up > 0 && fade > 0) {
        const g = c.createLinearGradient(ax, ay, ax, ay - 150 * up);
        g.addColorStop(0, rgba("white", 0.7 * fade)); g.addColorStop(1, rgba("white", 0));
        c.strokeStyle = g; c.lineWidth = 1;
        c.beginPath(); c.moveTo(ax, ay - 4); c.lineTo(ax, ay - 150 * up); c.stroke();
      }
      c.globalCompositeOperation = "source-over";
      c.fillStyle = "#fff";
      c.beginPath(); c.arc(ax, ay, 3.2 + 0.6 * Math.sin(k * TAU), 0, TAU); c.fill();
    };
    watch(sc, titleEl);
    if (!isStatic) MCscroll(() => { if (!running && sc.visible) sc.render(); });
    else addEventListener("scroll", () => sc.visible && sc.render(), { passive: true });
  }

  function progress(el) {
    const r = el.getBoundingClientRect();
    return clamp01((innerHeight - r.top) / (r.height + innerHeight));
  }
  function MCscroll(fn) {
    let q = false;
    addEventListener("scroll", () => { if (!q) { q = true; requestAnimationFrame(() => { q = false; fn(); }); } }, { passive: true });
  }

  /* =====================================================================================================
     2. How it works: one solar system, five tabs
     ===================================================================================================== */
  const orbitCanvas = root.querySelector(".bh-orbit");
  const tabs = [...root.querySelectorAll(".bh-tab")];
  const panel = root.querySelector(".bh-viz");
  if (!orbitCanvas || tabs.length !== 5) return;

  const DUR = 7600;
  const STILL = [3400, 4300, 4200, 5200, 5400]; // the moment each tab is shown as a still (reduced motion)
  // View per tab: camera tilt (rad), gravity well depth, agents' visibility, the "your Mac" boundary.
  const VIEW = [
    { tilt: 0.98, well: 0, agents: 0, bound: 0, p0: 2.55, p1: -1.45, p2: 0.55, g0: 2.9, g1: -0.2 },
    { tilt: 1.1, well: 1, agents: 0, bound: 0, p0: 2.45, p1: -1.15, p2: 0.7, g0: 2.9, g1: -0.2 },
    { tilt: 0, well: 0, agents: 1, bound: 0, p0: 2.35, p1: -1.75, p2: 0.75, g0: Math.PI, g1: 0 },
    { tilt: 0, well: 0, agents: 1, bound: 0, p0: 2.95, p1: -1.35, p2: 0.95, g0: 2.2, g1: -2.35 },
    { tilt: 0, well: 0, agents: 1, bound: 1, p0: 1.4, p1: -2.3, p2: -0.6, g0: 2.75, g1: -0.35 },
  ];
  // Each tab arranges the bodies for its story (p0-p2: GitHub, GitLab, Bitbucket; g0-g1: Claude Code, Codex, in
  // radians, counter-clockwise from the right); between tabs they glide along their orbits, within a tab they drift.
  const R1 = 0.46, RB = 0.645, R2 = 0.92; // agents, boundary, providers (units of R)
  const PROVIDERS = [
    { name: "GitHub", mark: "github", fill: "#f4f6fb", glow: "white", cadence: "every 5 min", period: 1900, off: 200, moons: 5 },
    { name: "GitLab", mark: "gitlab", fill: "#fc6d26", glow: "252,109,38", cadence: "every 15 min", period: 2900, off: 900, moons: 4 },
    { name: "Bitbucket", mark: "bitbucket", fill: "#2684ff", glow: "38,132,255", cadence: "every hour", period: 4300, off: 1500, moons: 6 },
  ];
  const AGENTS = [
    { name: "Claude Code", mark: "claude", fill: "#d97757", glow: "217,119,87" },
    { name: "Codex", mark: "openai", fill: "#f4f6fb", glow: "white" },
  ];

  const st = {
    visible: false, clock: 60000, active: 0, tabStart: 60000, prev: -1, prevStart: 0, switchAt: -1e9,
    from: { ...VIEW[0] }, view: { ...VIEW[0] },
  };
  let small = false;
  const O = surface(orbitCanvas, () => { small = O.w < 460; });
  O.scene = st;

  // ---- geometry ----
  let G = null; // per-frame: cx, cy, R, tilt cos/sin, well
  const wz = (r) => -G.well * (0.16 / (r + 0.18) - 0.1356);
  function proj(x, y, z = wz(Math.hypot(x, y))) {
    const depth = y * G.st - z * G.ct;
    const k = 1 / (1 + depth * 0.3 * G.st);
    return { x: G.cx + x * G.R * k, y: G.cy + (-y * G.ct - z * G.st) * G.R * k, k };
  }
  const polar = (r, a) => proj(r * Math.cos(a), r * Math.sin(a));
  const drift = (i) => 0.07 * Math.sin(st.clock * 0.00013 + i * 2.1);
  const provAngle = (i) => st.view["p" + i] + drift(i);
  const provPos = (i) => polar(R2, provAngle(i));
  const agentPos = (i) => polar(R1, st.view["g" + i] - drift(i + 3) * 1.4);
  const starPos = () => proj(0, 0);
  function bez(A, B, s, bend = 0.18) {
    const mx = (A.x + B.x) / 2, my = (A.y + B.y) / 2, dx = B.x - A.x, dy = B.y - A.y;
    const cx = mx - dy * bend, cy = my + dx * bend, u = 1 - s;
    return { x: u * u * A.x + 2 * u * s * cx + s * s * B.x, y: u * u * A.y + 2 * u * s * cy + s * s * B.y };
  }
  function strokeBez(c, A, B, s0, s1, bend, style, width = 1, dash) {
    if (s1 <= s0) return;
    c.strokeStyle = style; c.lineWidth = width; c.setLineDash(dash || []);
    c.beginPath();
    for (let k = 0; k <= 32; k++) { const p = bez(A, B, lerp(s0, s1, k / 32), bend); k ? c.lineTo(p.x, p.y) : c.moveTo(p.x, p.y); }
    c.stroke(); c.setLineDash([]);
  }
  function comet(c, A, B, s, bend, color, r = 2.4, tail = 0.16) {
    if (s <= 0 || s >= 1) return;
    const g0 = bez(A, B, Math.max(0, s - tail), bend), g1 = bez(A, B, s, bend);
    const g = c.createLinearGradient(g0.x, g0.y, g1.x, g1.y);
    g.addColorStop(0, rgba(color, 0)); g.addColorStop(1, rgba(color, 0.95));
    strokeBez(c, A, B, Math.max(0, s - tail), s, bend, g, r * 0.8);
    c.globalCompositeOperation = "lighter";
    glow(c, g1.x, g1.y, r * 7, color, 0.5);
    c.globalCompositeOperation = "source-over";
    c.fillStyle = "#fff";
    c.beginPath(); c.arc(g1.x, g1.y, r * 0.8, 0, TAU); c.fill();
  }

  function body(c, p, item, a, size, lit = 0) {
    if (a <= 0.01) return;
    c.save();
    c.globalAlpha *= a;
    const r = size * p.k;
    c.globalCompositeOperation = "lighter";
    glow(c, p.x, p.y, r * 3.4, item.glow, 0.16 + lit * 0.4);
    c.globalCompositeOperation = "source-over";
    c.fillStyle = "#0c1121";
    c.beginPath(); c.arc(p.x, p.y, r, 0, TAU); c.fill();
    c.strokeStyle = `rgba(255,255,255,${0.16 + lit * 0.4})`; c.lineWidth = 1;
    c.stroke();
    const m = r * 1.02;
    c.translate(p.x - m / 2, p.y - m / 2);
    c.scale(m / 24, m / 24);
    c.fillStyle = item.fill;
    c.fill(markPath(item.mark));
    c.restore();
  }

  function drawStar(c, t, flash = 0) {
    const p = starPos();
    c.globalCompositeOperation = "lighter";
    glow(c, p.x, p.y, 120 * p.k, "blue", 0.32 + flash * 0.2);
    glow(c, p.x, p.y, 54 * p.k, "cyan", 0.34 + flash * 0.3);
    glow(c, p.x + 8, p.y + 6, 60 * p.k, "violet", 0.22);
    if (c.createConicGradient) {
      const g = c.createConicGradient(t * 0.00012, p.x, p.y);
      g.addColorStop(0, "rgba(56,200,245,0.0)"); g.addColorStop(0.2, "rgba(56,200,245,0.32)"); g.addColorStop(0.45, "rgba(59,130,246,0.0)");
      g.addColorStop(0.7, "rgba(139,92,246,0.3)"); g.addColorStop(1, "rgba(56,200,245,0.0)");
      c.fillStyle = g;
      c.beginPath(); c.arc(p.x, p.y, 26 * p.k, 0, TAU); c.fill();
    }
    // A faint four-point flare, so it reads as a star rather than a planet.
    const fl = (30 + flash * 14) * p.k;
    for (const [dx, dy] of [[1, 0], [0, 1]]) {
      const g = c.createLinearGradient(p.x - dx * fl, p.y - dy * fl, p.x + dx * fl, p.y + dy * fl);
      g.addColorStop(0, "rgba(200,225,255,0)"); g.addColorStop(0.5, `rgba(235,244,255,${0.55 + flash * 0.3})`); g.addColorStop(1, "rgba(200,225,255,0)");
      c.strokeStyle = g; c.lineWidth = 1;
      c.beginPath(); c.moveTo(p.x - dx * fl, p.y - dy * fl); c.lineTo(p.x + dx * fl, p.y + dy * fl); c.stroke();
    }
    c.globalCompositeOperation = "source-over";
    const core = c.createRadialGradient(p.x, p.y, 0, p.x, p.y, 9 * p.k);
    core.addColorStop(0, "#ffffff"); core.addColorStop(0.55, "#cfe1ff"); core.addColorStop(1, "rgba(120,160,255,0)");
    c.fillStyle = core;
    c.beginPath(); c.arc(p.x, p.y, 9 * p.k, 0, TAU); c.fill();
    return p;
  }

  // ---- base: rings, well grid, boundary, bodies ----
  function drawBase(c, t) {
    const V = st.view;
    const ringPoly = (r) => { c.beginPath(); for (let k = 0; k <= 144; k++) { const a = (k / 144) * TAU; const p = polar(r, a); k ? c.lineTo(p.x, p.y) : c.moveTo(p.x, p.y); } };
    // Gravity-well grid (Signal) fading into plain orbit rings (the rest).
    if (V.well > 0.01) {
      c.lineWidth = 1;
      for (const r of [0.1, 0.16, 0.24, 0.34, 0.46, 0.6, 0.76, 0.92, 1.08]) { c.strokeStyle = rgba("white", 0.075 * V.well); ringPoly(r); c.stroke(); }
      for (let k = 0; k < 30; k++) {
        const a = (k / 30) * TAU;
        c.strokeStyle = rgba("white", 0.06 * V.well);
        c.beginPath();
        for (let j = 0; j <= 24; j++) { const r = lerp(0.07, 1.12, j / 24); const p = polar(r, a); j ? c.lineTo(p.x, p.y) : c.moveTo(p.x, p.y); }
        c.stroke();
      }
    }
    const plain = 1 - V.well * 0.6;
    c.lineWidth = 1;
    for (const [r, a] of [[0.2, 0.05], [R1, 0.06 + 0.08 * V.agents], [0.8, 0.04], [R2, 0.13], [1.06, 0.035]]) {
      c.strokeStyle = rgba("white", a * plain); ringPoly(r); c.stroke();
    }
    // "Your Mac": the boundary nothing crosses without your approval.
    if (V.bound > 0.01) {
      const g = c.createLinearGradient(G.cx - G.R * RB, 0, G.cx + G.R * RB, 0);
      g.addColorStop(0, rgba("cyan", 0.7 * V.bound)); g.addColorStop(0.5, rgba("blue", 0.7 * V.bound)); g.addColorStop(1, rgba("violet", 0.7 * V.bound));
      c.strokeStyle = g; c.lineWidth = 1.2; c.setLineDash([3, 5]); c.lineDashOffset = -t * 0.004;
      ringPoly(RB); c.stroke(); c.setLineDash([]);
      c.globalCompositeOperation = "lighter";
      c.strokeStyle = rgba("blue", 0.08 * V.bound); c.lineWidth = 10; ringPoly(RB); c.stroke();
      c.globalCompositeOperation = "source-over";
      const bot = polar(RB, -Math.PI / 2);
      label(c, "YOUR MAC", bot.x, bot.y + 15, { align: "center", size: 10, weight: 600, color: rgba("white", 0.72), alpha: V.bound });
    }
  }
  function drawBodies(c, lit) {
    const V = st.view;
    PROVIDERS.forEach((pr, i) => {
      const p = provPos(i);
      body(c, p, pr, 1, small ? 14 : 17, lit.prov[i] || 0);
      label(c, pr.name, p.x, p.y + (small ? 25 : 30) * p.k, { align: "center", font: UI, size: small ? 11 : 12, weight: 600, color: rgba("white", 0.8) });
    });
    if (V.agents > 0.01) AGENTS.forEach((ag, i) => {
      const p = agentPos(i);
      body(c, p, ag, V.agents, small ? 13 : 15, lit.agent[i] || 0);
      label(c, ag.name, p.x, p.y + (small ? 23 : 27), { align: "center", font: UI, size: small ? 11 : 12, weight: 600, color: rgba("white", 0.8), alpha: V.agents });
    });
  }

  /* ---- Tab 1: Sync. Each account pulses at its own cadence; only the changed pull request comes in. ---- */
  function moonPos(i, m, T) {
    const pr = PROVIDERS[i], a = provAngle(i);
    const cxp = R2 * Math.cos(a), cyp = R2 * Math.sin(a);
    const ma = (m / pr.moons) * TAU + T * 0.00022 * (i % 2 ? -1 : 1);
    const mr = (small ? 0.075 : 0.068) + (m % 2) * 0.022;
    return proj(cxp + mr * Math.cos(ma), cyp + mr * Math.sin(ma));
  }
  function layerSync(c, t, A, lit) {
    const T = st.clock, star = starPos();
    PROVIDERS.forEach((pr, i) => {
      const P = provPos(i);
      const k = Math.floor((t - pr.off) / pr.period);
      const tp = pr.off + k * pr.period, u = t - tp;
      const changed = k >= 0 ? 1 + Math.floor(hash(i * 31 + k) * (pr.moons - 1)) : -1; // moon 0 is a merged PR
      for (let m = 0; m < pr.moons; m++) {
        const p = moonPos(i, m, T);
        if (m === 0 && i === 0) { // merged: hollow, never read again
          c.globalAlpha = A; ring(c, p.x, p.y, 2.6, "gray", 0.6); c.globalAlpha = 1;
          continue;
        }
        const on = m === changed && k >= 0 ? env(u, 450, 1900, 250) : 0;
        c.globalAlpha = A;
        c.fillStyle = on > 0 ? rgba("cyan", 0.4 + 0.6 * on) : rgba("white", 0.32);
        c.beginPath(); c.arc(p.x, p.y, 2 + on, 0, TAU); c.fill();
        if (on > 0) { c.globalCompositeOperation = "lighter"; glow(c, p.x, p.y, 14, "cyan", 0.5 * on); c.globalCompositeOperation = "source-over"; }
        c.globalAlpha = 1;
      }
      if (k < 0) return;
      c.save(); c.globalAlpha = A;
      // The list request goes out...
      strokeBez(c, star, P, 0, 1, 0.06, rgba("white", 0.07 * env(u, 0, 1600)), 1);
      comet(c, star, P, win(u, 0, 480), 0.06, "white", 1.8, 0.2);
      ring(c, P.x, P.y, 18 + easeOut(win(u, 420, 1200)) * 26, "white", 0.3 * (1 - win(u, 420, 1200)));
      // ...and only the changed pull request is read in full and comes back.
      const M = moonPos(i, changed, T);
      comet(c, M, star, win(u, 750, 1650), -0.12, "cyan", 2.2);
      if (u > 1650 && u < 2300) lit.star = Math.max(lit.star, 1 - win(u, 1650, 2300));
      lit.prov[i] = Math.max(lit.prov[i] || 0, 0.6 * (1 - win(u, 420, 1100)) * (u > 420 ? 1 : 0));
      c.restore();
      label(c, pr.cadence, P.x, P.y + (small ? 39 : 45) * P.k, { align: "center", size: small ? 9.5 : 10.5, color: rgba("white", 0.5), alpha: A });
    });
    const gh = moonPos(0, 0, T);
    if (!small) label(c, "merged · never read again", gh.x + 10, gh.y - 10, { size: 10, color: rgba("gray", 0.85), alpha: A * 0.9 });
    label(c, "changed first · quiet less often", star.x, star.y + 40, { align: "center", size: small ? 9.5 : 10.5, color: rgba("cyan", 0.85), alpha: A });
  }

  /* ---- Tab 2: Signal. Events spiral down the well; noise is flung away; one alert per pull request. ---- */
  const SIGNALS = [
    { text: "review comment · Priya", color: "acc" }, { text: "CI failed · unit-tests", color: "needs" },
    { text: "review requested · Tomás", color: "vio" }, { text: "changes requested · Devon", color: "needs" },
    { text: "reply · Mei", color: "acc" },
  ];
  const NOISE = ["your own reply", "green re-run", "check recovered", "your own reply", "green re-run"];
  const CUES = ["checkout-api #482 · 2 comments, 1 failed check", "ledger #1290 · review requested", "web-dashboard #77 · changes requested"];
  const SPER = 230, SLIFE = 2600;
  function layerSignal(c, t, A, lit) {
    const star = starPos();
    const first = Math.max(0, Math.floor((t - SLIFE) / SPER) - 1), lastI = Math.floor(t / SPER);
    let labels = 0;
    for (let i = first; i <= lastI; i++) {
      const t0 = i * SPER + hash(i * 3) * 120, s = (t - t0) / SLIFE;
      if (s < 0 || s > 1.1) continue;
      const src = Math.floor(hash(i * 5 + 1) * 3);
      const a0 = provAngle(src) + (hash(i * 7) - 0.5) * 0.25;
      const noise = hash(i * 11 + 2) < 0.42;
      const at = (u) => {
        if (!noise) { const r = R2 * Math.pow(1 - u, 1.25); return polar(Math.max(0.02, r), a0 + u * 2.1); }
        const r = u < 0.35 ? R2 * (1 - u * 0.5) : R2 * (0.825 + (u - 0.35) * 0.75);
        return polar(r, a0 + u * 0.9 * (i % 2 ? 1 : -1));
      };
      if (s > 1) { if (!noise) lit.star = Math.max(lit.star, 1 - (s - 1) * 10); continue; }
      const kind = noise ? null : SIGNALS[i % SIGNALS.length];
      const col = noise ? "gray" : kind.color;
      const alpha = (noise ? 0.5 * (1 - win(s, 0.45, 0.85)) : 0.95) * Math.min(1, s * 6) * A;
      if (alpha <= 0.01) continue;
      c.strokeStyle = rgba(col, alpha * 0.7); c.lineWidth = noise ? 1 : 1.4; c.lineCap = "round";
      c.beginPath();
      for (let k = 0; k <= 10; k++) { const p = at(Math.max(0, s - 0.12 + 0.012 * k)); k ? c.lineTo(p.x, p.y) : c.moveTo(p.x, p.y); }
      c.stroke();
      const h = at(s);
      c.fillStyle = rgba(noise ? "gray" : "white", alpha);
      c.beginPath(); c.arc(h.x, h.y, (noise ? 1.4 : 2) * h.k, 0, TAU); c.fill();
      if (!noise) { c.globalCompositeOperation = "lighter"; glow(c, h.x, h.y, 12, col, 0.4 * alpha); c.globalCompositeOperation = "source-over"; }
      if (i % 4 === 0 && labels < (small ? 2 : 4)) {
        const la = env(s, 0.04, noise ? 0.62 : 0.5, 0.08) * A;
        if (la > 0.02) { labels++; label(c, noise ? NOISE[(i >> 2) % NOISE.length] : kind.text, h.x + 9, h.y - 9, { size: small ? 9.5 : 10.5, dot: rgba(col, 0.95), color: rgba(noise ? "gray" : "white", noise ? 0.7 : 0.82), alpha: la * (noise ? 0.85 : 1) }); }
      }
    }
    // Condensed into one cue per pull request.
    const ck = Math.floor(t / 2500), cu = t - ck * 2500;
    ring(c, star.x, star.y, 10 + easeOut(win(cu, 0, 1100)) * 40, "white", 0.45 * (1 - win(cu, 0, 1100)) * A);
    const cueText = CUES[ck % CUES.length];
    label(c, small ? cueText.split(" · ")[0] : cueText, star.x, star.y + 44, { align: "center", size: small ? 10 : 11, dot: rgba("cyan", 1), color: rgba("white", 0.9), alpha: env(cu, 80, 2400, 260) * A });
    label(c, "one alert per pull request", star.x, star.y + 62, { align: "center", size: 10, color: rgba("white", 0.45), alpha: A });
  }

  /* ---- Tab 3: Handoff. With MCP (a live two-way line) to Claude Code; without MCP (one prompt) to Codex. ---- */
  const TOOLS = ["get_task", "claim_task", "update_task", "report_changes", "report_tests", "submit_result"];
  function layerHandoff(c, t, A, lit) {
    const star = starPos(), cl = agentPos(0), cx = agentPos(1);
    c.save(); c.globalAlpha = A;
    // "Fix now", pressed.
    const pa = env(t, 150, 1500, 260), press = env(t, 760, 980, 110);
    pill(c, "Fix now", star.x, star.y + 46, { alpha: pa, press });
    if (t > 760 && t < 1500) ring(c, star.x, star.y + 46, 12 + easeOut(win(t, 760, 1300)) * 26, "acc", 0.6 * (1 - win(t, 760, 1300)));
    // With MCP.
    const s1 = ease(win(t, 1000, 2000));
    const line = c.createLinearGradient(star.x, star.y, cl.x, cl.y);
    line.addColorStop(0, rgba("cyan", 0.75)); line.addColorStop(1, rgba("violet", 0.75));
    strokeBez(c, star, cl, 0, s1, 0.2, line, 1.3);
    comet(c, star, cl, s1 < 1 ? s1 : 0, 0.2, "cyan", 2.6);
    if (t > 2000) {
      lit.agent[0] = Math.max(lit.agent[0] || 0, 1 - win(t, 2000, 2700));
      const j = Math.floor((t - 2000) / 720), u = (t - 2000) % 720;
      if (j < TOOLS.length) {
        const out = j % 2 === 1; // claim and report travel from the agent to MergeCue too
        const s = ease(win(u, 0, 560));
        out ? comet(c, cl, star, s, -0.2, "violet", 2) : comet(c, star, cl, s, 0.2, "cyan", 2);
        const mid = bez(star, cl, 0.5, 0.2);
        label(c, TOOLS[j], mid.x, mid.y - 16, { align: "center", size: small ? 10 : 11, color: rgba("cyan", 0.95), dot: rgba("cyan", 0.9), alpha: env(u, 0, 720, 140) });
      }
      // Its own isolated worktree.
      c.setLineDash([2, 4]); c.lineDashOffset = -t * 0.01;
      ring(c, cl.x, cl.y, (small ? 22 : 27), "white", 0.5 * win(t, 2300, 2900));
      c.setLineDash([]);
      label(c, "isolated worktree", cl.x - (small ? 30 : 36), cl.y, { align: "right", size: small ? 9.5 : 10.5, color: rgba("white", 0.62), alpha: win(t, 2400, 3000) });
    }
    label(c, "With MCP", cl.x, cl.y + (small ? 40 : 45), { align: "center", size: 10.5, weight: 600, color: rgba("cyan", 0.95), alpha: win(t, 1400, 1900) });
    // Without MCP: one self-contained prompt.
    const s2 = ease(win(t, 1700, 3100));
    strokeBez(c, star, cx, 0, s2, -0.22, rgba("white", 0.32), 1, [3, 4]);
    if (s2 > 0 && s2 < 1) {
      const p = bez(star, cx, s2, -0.22);
      c.fillStyle = "#e9eefb"; c.strokeStyle = rgba("acc", 0.9);
      c.beginPath(); c.roundRect(p.x - 5, p.y - 6.5, 10, 13, 2); c.fill();
      c.fillStyle = rgba("blue", 0.9); for (let r = 0; r < 3; r++) c.fillRect(p.x - 3, p.y - 3.5 + r * 3, r === 2 ? 4 : 6, 1);
    }
    if (t > 3100) lit.agent[1] = Math.max(lit.agent[1] || 0, 1 - win(t, 3100, 3800));
    label(c, "Without MCP · one prompt", cx.x, cx.y + (small ? 40 : 45), { align: "center", size: 10.5, weight: 600, color: rgba("white", 0.72), alpha: win(t, 2600, 3100) });
    c.restore();
  }

  /* ---- Tab 4: Review. The work returns: the diff, the tests the agent ran, the risks it noticed. ---- */
  function layerReview(c, t, A, lit) {
    const star = starPos(), cl = agentPos(0), cx = agentPos(1);
    c.save(); c.globalAlpha = A;
    strokeBez(c, cl, star, 0, 1, -0.2, rgba("white", 0.06), 1);
    comet(c, cl, star, ease(win(t, 250, 1500)), -0.2, "violet", 2.8, 0.22);
    comet(c, cx, star, ease(win(t, 900, 2100)), 0.22, "white", 2, 0.18);
    label(c, "pasted answer", cx.x, cx.y + (small ? 40 : 45), { align: "center", size: 10.5, color: rgba("white", 0.6), alpha: env(t, 900, 3200) });
    if (t > 1500 && t < 2300) lit.star = Math.max(lit.star, 1 - win(t, 1500, 2300));
    // Readout beside the star.
    const rows = [
      { kind: "diff", text: "+42 \u22127 · 3 files", color: "white" },
      { kind: "dot", text: "128 tests passed", color: "mint" },
      { kind: "dot", text: "1 risk noted", color: "wait" },
      { kind: "dot", text: "2 findings as draft comments", color: "vio" },
    ];
    const right = !small;
    const ox = right ? star.x + 48 : star.x - 84, oy = right ? star.y - 40 : star.y + 40;
    const a0 = win(t, 1700, 2100);
    if (a0 > 0) {
      c.strokeStyle = rgba("white", 0.22 * a0); c.lineWidth = 1;
      c.beginPath();
      if (right) { c.moveTo(star.x + 14, star.y); c.lineTo(ox - 10, star.y); c.moveTo(ox - 10, oy - 4); c.lineTo(ox - 10, oy + 3 * 22 + 4); }
      else { c.moveTo(star.x, star.y + 14); c.lineTo(star.x, oy - 8); }
      c.stroke();
    }
    rows.forEach((r, k) => {
      const a = easeOut(win(t, 1900 + k * 420, 2300 + k * 420));
      if (a <= 0) return;
      const y = oy + k * 22, x = ox + (1 - a) * 8;
      c.globalAlpha = A * a;
      if (r.kind === "diff") {
        const bars = [1, 1, 1, 0, 1, 1, 0];
        bars.forEach((b, j) => { c.fillStyle = b ? rgba("mint", 0.9) : rgba("needs", 0.9); c.fillRect(x + j * 4, y - 4, 3, 8); });
        label(c, r.text, x + 34, y, { size: small ? 10 : 11, color: rgba("white", 0.88) });
      } else {
        label(c, r.text, x, y, { size: small ? 10 : 11, dot: rgba(r.color, 1), color: rgba("white", 0.86) });
      }
      c.globalAlpha = A;
    });
    c.restore();
  }

  /* ---- Tab 5: Approve, locally. The reply waits at the edge of your Mac until you approve it. ---- */
  function layerApprove(c, t, A, lit) {
    const star = starPos(), gh = provPos(0);
    c.save(); c.globalAlpha = A;
    // Keychain lock at the star.
    const la = win(t, 200, 700);
    if (la > 0) {
      const x = star.x, y = star.y + 34;
      c.globalAlpha = A * la;
      c.strokeStyle = rgba("white", 0.85); c.lineWidth = 1.4;
      c.beginPath(); c.arc(x, y - 4, 3.6, Math.PI, TAU); c.lineTo(x + 3.6, y - 1); c.moveTo(x - 3.6, y - 1); c.lineTo(x - 3.6, y - 4); c.stroke();
      c.fillStyle = rgba("white", 0.85); c.beginPath(); c.roundRect(x - 5.5, y - 1.5, 11, 8, 2); c.fill();
      label(c, "tokens in the Keychain", x, y + 18, { align: "center", size: small ? 9.5 : 10.5, color: rgba("white", 0.6) });
      c.globalAlpha = A;
    }
    // The gate on the boundary, along the line to GitHub.
    const dir = Math.atan2(-(gh.y - star.y), gh.x - star.x); // plane angle (tilt is 0 here)
    const gate = polar(RB, dir);
    const toGate = ease(win(t, 700, 1800));
    const g0 = { x: star.x, y: star.y };
    const along = (s) => ({ x: lerp(g0.x, gh.x, s), y: lerp(g0.y, gh.y, s) });
    const gs = RB / R2;
    c.strokeStyle = rgba("white", 0.08); c.lineWidth = 1;
    c.beginPath(); c.moveTo(star.x, star.y); c.lineTo(gh.x, gh.y); c.stroke();
    const crossed = ease(win(t, 3800, 5000));
    const s = toGate * gs + crossed * (1 - gs);
    const waiting = t > 1800 && t < 3800;
    if (t > 700 && t < 5000) {
      const p = along(s);
      c.globalCompositeOperation = "lighter"; glow(c, p.x, p.y, 18, waiting ? "wait" : "acc", 0.7); c.globalCompositeOperation = "source-over";
      c.fillStyle = "#fff"; c.beginPath(); c.arc(p.x, p.y, 2.6, 0, TAU); c.fill();
    }
    if (waiting) {
      const u = (t - 1800) % 900;
      ring(c, gate.x, gate.y, 6 + easeOut(u / 900) * 20, "wait", 0.6 * (1 - u / 900));
    }
    // Label on the far side of the gate, away from the star.
    // Status to the right of the gate, the Approve button at the gate's left.
    const lx = gate.x + 16, ly = gate.y + 1, al = "left", bx = gate.x - (small ? 50 : 56), by = gate.y;
    label(c, small ? "waiting for you" : "waiting for your approval", lx, ly, { align: al, size: small ? 10 : 11, dot: rgba("wait", 1), color: rgba("white", 0.86), alpha: env(t, 1900, 3600, 240) });
    pill(c, "Approve", bx, by, { alpha: env(t, 2700, 4000, 240), press: env(t, 3350, 3600, 100) });
    if (t > 3350 && t < 4000) ring(c, bx, by, 12 + easeOut(win(t, 3350, 3900)) * 24, "acc", 0.6 * (1 - win(t, 3350, 3900)));
    label(c, small ? "approved" : "Approved: post reply", lx, ly, { align: al, size: small ? 10 : 11, dot: rgba("mint", 1), color: rgba("white", 0.86), alpha: env(t, 3700, 5200, 240) });
    if (t > 5000) lit.prov[0] = Math.max(lit.prov[0] || 0, 1 - win(t, 5000, 6200));
    label(c, "reply posted", gh.x, gh.y - (small ? 28 : 34), { align: "center", size: small ? 10 : 11, dot: rgba("mint", 1), color: rgba("white", 0.86), alpha: env(t, 5000, 7400, 300) });
    // Nothing else leaves.
    const b = polar(1.0, -Math.PI / 2);
    label(c, "no telemetry · no server of ours", b.x, Math.min(O.h - 12, b.y + 22), { align: "center", size: small ? 9.5 : 10.5, color: rgba("white", 0.45), alpha: win(t, 600, 1200) });
    c.restore();
  }

  const LAYERS = [layerSync, layerSignal, layerHandoff, layerReview, layerApprove];

  // ---- frame ----
  st.advance = (dt) => {
    st.clock += dt;
    if (st.clock - st.tabStart >= DUR) select((st.active + 1) % 5, false);
  };
  st.render = () => {
    const { ctx: c, w, h, dpr } = O;
    if (!w) return;
    // View morph between tabs.
    const m = isStatic ? 1 : ease(win(st.clock - st.switchAt, 0, 1300));
    const to = VIEW[st.active];
    for (const k in to) {
      let a = st.from[k], b = to[k];
      if (k[0] === "p" || k[0] === "g") b = a + ((((b - a + Math.PI) % TAU) + TAU) % TAU - Math.PI);
      st.view[k] = lerp(a, b, m);
    }
    const V = st.view;
    const size = Math.min(w, h);
    G = { cx: w / 2, R: size * (small ? 0.45 : 0.43), well: V.well, ct: Math.cos(V.tilt), st: Math.sin(V.tilt) };
    G.cy = h / 2 - V.well * size * 0.05;
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    c.clearRect(0, 0, w, h);
    const t = st.clock - st.tabStart;
    const lit = { star: 0, prov: [], agent: [] };
    drawBase(c, st.clock);
    const ain = isStatic ? 1 : easeOut(win(st.clock - st.switchAt, 350, 900));
    if (st.prev >= 0 && !isStatic) {
      const aout = 1 - win(st.clock - st.switchAt, 0, 380);
      if (aout > 0) LAYERS[st.prev](c, st.clock - st.prevStart, aout, { star: 0, prov: [], agent: [] });
    }
    LAYERS[st.active](c, t, ain, lit);
    drawStar(c, st.clock, lit.star);
    drawBodies(c, lit);
    bars();
  };

  function bars() {
    tabs.forEach((b, i) => {
      const fill = b.querySelector(".bh-bar i");
      if (fill) fill.style.transform = `scaleX(${i === st.active ? clamp01((st.clock - st.tabStart) / DUR).toFixed(4) : 0})`;
    });
  }

  function select(i, user) {
    st.from = { ...st.view };
    st.prev = st.active === i ? -1 : st.active;
    st.prevStart = st.tabStart;
    st.active = i;
    st.switchAt = st.clock;
    st.tabStart = st.clock;
    if (isStatic) st.clock = st.tabStart + STILL[i];
    tabs.forEach((b, j) => {
      const on = j === i;
      b.setAttribute("aria-selected", on ? "true" : "false");
      b.tabIndex = on ? 0 : -1;
    });
    panel.setAttribute("aria-labelledby", tabs[i].id);
    if (user) tabs[i].focus({ preventScroll: true });
    if (isStatic || !running) st.render();
  }

  tabs.forEach((b, i) => {
    b.addEventListener("click", () => { if (i !== st.active) select(i, false); });
    b.addEventListener("keydown", (e) => {
      const k = e.key;
      let n = null;
      if (k === "ArrowDown" || k === "ArrowRight") n = (st.active + 1) % 5;
      else if (k === "ArrowUp" || k === "ArrowLeft") n = (st.active + 4) % 5;
      else if (k === "Home") n = 0;
      else if (k === "End") n = 4;
      if (n !== null) { e.preventDefault(); select(n, true); }
    });
  });

  if (seek && seek.tab >= 0) {
    st.active = seek.tab;
    st.view = { ...VIEW[seek.tab] }; st.from = { ...VIEW[seek.tab] };
    st.tabStart = 60000; st.clock = 60000 + seek.ms;
    tabs.forEach((b, j) => { b.setAttribute("aria-selected", j === seek.tab ? "true" : "false"); b.tabIndex = j === seek.tab ? 0 : -1; });
  } else if (reduced) {
    st.clock = st.tabStart + STILL[0];
  }
  watch(st, orbitCanvas);
})();
