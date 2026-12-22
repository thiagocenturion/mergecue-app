/* Owned by the features-b section agent: the animated stages of feature rows 5-7.
   5 "Read the patch, then decide"  the result review (ReviewCenterCard, WhatChangedCard, TestsCard, HeadCheckCard), and
                                    Send Back with Notes (ReviewGateBar, SendBackSheet, the handoff's "Sent back" callout)
   6 "Nothing posts without you"    Publish changes menu, ApprovalSheet for replies / resolve, BannerView
   7 "Your checkout stays yours"    TaskActivityPanel (the split view beside a task), the owner's terminal, the Apply patch sheet
   Copy and behaviour follow the app (Sources/MergeCueUI/Window/Tasks/TaskReview.swift, TaskPanels.swift,
   MergeCueEngine/ReviewGate/*.swift, WorkspaceInspector). Data: the fictional Harborline company.

   Debug seek (frames for screenshots, no loop): ?features-b=<stage>:<case>[:<hold>] where stage is patch, approve or
   checkout, case counts from 1, hold is the n-th pause inside that case (default: its last). Example:
   ?features-b=approve:3:2. Several stages: ?features-b=patch:2,approve:1. */
(function () {
  "use strict";
  // The approving button reads as the action it approves (app: ApprovalCopy.approveTitle, commit c0d13ad).
  const APPROVE_TITLE = { "Apply patch": "Apply Patch", "Post reply": "Post Reply", "Resolve thread": "Resolve Thread", "Post comment": "Post Comment" };

  /* ---------- Glyphs: SF Symbol look-alikes (copied from demo/icons.js) and provider marks ---------- */
  const S = (body, w) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w || 1.75}" stroke-linecap="round" stroke-linejoin="round">${body}</svg>`;
  const F = (body) => `<svg viewBox="0 0 24 24" fill="currentColor">${body}</svg>`;
  const docPath = "M7.2 3.2h6.3l5.3 5.3v10.3a2 2 0 0 1-2 2H7.2a2 2 0 0 1-2-2V5.2a2 2 0 0 1 2-2z";
  const foldPath = "M13.3 3.4v3.6a1.6 1.6 0 0 0 1.6 1.6h3.7";
  const I = {
    docText: S(`<path d="${docPath}"/><path d="${foldPath}"/><path d="M8.8 13.2h6.4M8.8 16.4h6.4"/>`, 1.6),
    dots: F('<circle cx="5.6" cy="12" r="1.75"/><circle cx="12" cy="12" r="1.75"/><circle cx="18.4" cy="12" r="1.75"/>'),
    x: S('<path d="m6.3 6.3 11.4 11.4M17.7 6.3 6.3 17.7"/>', 2.4),
    check: S('<path d="m5.2 12.6 4.4 4.5 9.2-10.4"/>', 3),
    checkCircle: S('<circle cx="12" cy="12" r="8.8"/><path d="m8.2 12.4 2.7 2.8 5-5.9"/>', 1.6),
    checkFill: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.6" fill="currentColor"/><path d="m7.8 12.3 2.9 3 5.6-6.4" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    info: S('<circle cx="12" cy="12" r="8.8"/><path d="M10.3 10.8H12v5.6M10.1 16.4h3.8"/>', 1.5).replace("</svg>", '<circle cx="11.9" cy="7.9" r="1.1" fill="currentColor"/></svg>'),
    flask: S('<path d="M9.4 3.6h5.2M10.4 3.8v5.1L5 18.4c-.6 1 .1 2.2 1.3 2.2h11.4c1.2 0 1.9-1.2 1.3-2.2l-5.4-9.5V3.8"/><path d="M7.4 14.4h9.2"/>', 1.6),
    trash: S('<path d="M4.4 6.4h15.2M9.6 6.2V4.6c0-.6.4-1 1-1h2.8c.6 0 1 .4 1 1v1.6M6.2 6.6l.9 12.4c.1 1 .9 1.7 1.9 1.7h6c1 0 1.8-.7 1.9-1.7l.9-12.4M10 10v7.4M14 10v7.4"/>', 1.6),
    share: S('<path d="M12 14.4V3.8M8.6 7l3.4-3.4L15.4 7"/><path d="M8.4 10.4H7.2a2 2 0 0 0-2 2v6.2a2 2 0 0 0 2 2h9.6a2 2 0 0 0 2-2v-6.2a2 2 0 0 0-2-2h-1.2"/>', 1.6),
    reply: S('<path d="M10.6 5.6 4 11.2l6.6 5.6v-3.3c4.2 0 7 1.4 8.8 4.6-.4-5.6-3.6-9-8.8-9.3z"/>', 1.9),
    bubble: S('<path d="M6.6 4.6h10.8a3.3 3.3 0 0 1 3.3 3.3v5.8a3.3 3.3 0 0 1-3.3 3.3h-6.1l-3.6 3.1c-.4.3-.9.1-.9-.4v-2.7h-.2a3.3 3.3 0 0 1-3.3-3.3V7.9a3.3 3.3 0 0 1 3.3-3.3z"/>', 1.6),
    checkBubble: S('<path d="M6.6 4.6h10.8a3.3 3.3 0 0 1 3.3 3.3v5.8a3.3 3.3 0 0 1-3.3 3.3h-6.1l-3.6 3.1c-.4.3-.9.1-.9-.4v-2.7h-.2a3.3 3.3 0 0 1-3.3-3.3V7.9a3.3 3.3 0 0 1 3.3-3.3z"/><path d="m8.8 10.9 2.2 2.2 4.2-4.6"/>', 1.7),
    download: S('<path d="M12 3.8v10.6M8.6 11l3.4 3.4 3.4-3.4"/><path d="M8.4 8.4H7.2a2 2 0 0 0-2 2v8.2a2 2 0 0 0 2 2h9.6a2 2 0 0 0 2-2v-8.2a2 2 0 0 0-2-2h-1.2"/>', 1.8),
    copy: S('<path d="M9.6 6.8V5.4a2 2 0 0 1 2-2h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2h-1.2"/><path d="M5.6 6.9h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2H5.6a2 2 0 0 1-2-2V8.9a2 2 0 0 1 2-2z"/>', 1.6),
    branch: S('<path d="M12 20.4v-6.5c0-1.2-.4-2-1.2-2.8L6.4 6.6"/><path d="M12 13.9c0-1.2.4-2 1.2-2.8l4.4-4.5"/>', 1.7).replace("</svg>", '<path d="M4.4 4.4h5L4.4 9.4zM19.6 4.4h-5l5 5z" fill="currentColor" stroke="currentColor" stroke-width=".8" stroke-linejoin="round"/></svg>'),
    warnFill: '<svg viewBox="0 0 24 24"><path d="M10.2 3.9c.8-1.4 2.8-1.4 3.6 0l7.6 13.3c.8 1.4-.2 3.1-1.8 3.1H4.4c-1.6 0-2.6-1.7-1.8-3.1z" fill="currentColor"/><path d="M12 8.4v5.4" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="16.9" r="1.3" fill="#fff"/></svg>',
    hand: F('<path d="M8.2 11.4V5.6a1.4 1.4 0 0 1 2.8 0v5.2V4.4a1.4 1.4 0 0 1 2.8 0v6.4V5.4a1.4 1.4 0 0 1 2.8 0v6.8-3.4a1.4 1.4 0 0 1 2.8 0v6.4c0 3.6-2.6 6.4-6.2 6.4h-.8c-2 0-3.4-.8-4.6-2.4l-3.4-4.6a1.5 1.5 0 0 1 2.2-2l1.6 1.6z"/>'),
    pencil: S('<path d="M5 19.2 6 15.6 17.2 4.4l2.4 2.4L8.4 18z"/>', 1.7),
    person: F('<circle cx="12" cy="8" r="4"/><path d="M4.6 19.6c0-3.8 3.3-6 7.4-6s7.4 2.2 7.4 6c0 .6-.4.9-1 .9H5.6c-.6 0-1-.3-1-.9z"/>'),
    sparkles: F('<path d="M13.8 6.8c.6 5 1.800 6.800 7.400 7.400-5.600.6-6.800 1.800-7.400 7.400-.6-5.600-1.800-6.800-7.400-7.400 5.600-.6 6.800-1.800 7.400-7.400z"/><path d="M6.200 2.600c.35 2.600.9 3.250 3.400 3.600-2.500.35-3.050 1-3.400 3.600-.35-2.600-.9-3.250-3.400-3.600 2.500-.35 3.050-1 3.400-3.600z"/>'),
    refresh: S('<path d="M18.6 12.6a6.7 6.7 0 1 1-2-5.4"/><path d="M15 3.6l2.8 3.6-3.6 2.6"/>', 2.1),
    minus: S('<circle cx="12" cy="12" r="8.8"/><path d="M8 12h8"/>', 1.6),
    uturn: S('<path d="M9.2 5.4 4.6 10l4.6 4.6"/><path d="M5 10h9.4a5 5 0 0 1 0 10h-2.6"/>', 1.9),
    lockShield: S('<path d="M12 3.4 5.2 6v5.4c0 4.3 2.9 7.8 6.8 9.4 3.9-1.6 6.8-5.1 6.8-9.4V6z"/><rect x="9.2" y="11" width="5.6" height="4.4" rx="1" fill="currentColor" stroke="none"/><path d="M10.4 11V9.6a1.6 1.6 0 0 1 3.2 0V11"/>', 1.5),
    clock: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 7.2v5h3.6"/>', 1.8),
    spark: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M11 2.6h2l-.2 7 4.9-5 1.4 1.4-5 4.9 7-.2v2l-7-.2 5 4.9-1.4 1.4-4.9-5 .2 7h-2l.2-7-4.9 5-1.4-1.4 5-4.9-7 .2v-2l7 .2-5-4.9 1.4-1.4 4.9 5z"/></svg>',
    arrowR: S('<path d="M5 12h13.4M13.4 6.8 18.6 12l-5.2 5.2"/>', 2.2)
  };
  const BRANDS = /* Simple Icons path data, CC0 (as in BrandMarks.swift). */ {"github": "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12", "gitlab": "m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z", "bitbucket": "M.778 1.213a.768.768 0 00-.768.892l3.263 19.81c.084.5.515.868 1.022.873H19.95a.772.772 0 00.77-.646l3.27-20.03a.768.768 0 00-.768-.891zM14.52 15.53H9.522L8.17 8.466h7.561z"};
  const GL = '<linearGradient id="fb-g-gl" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#FCA326"/><stop offset=".5" stop-color="#FC6D26"/><stop offset="1" stop-color="#E24329"/></linearGradient>';
  const BB = '<linearGradient id="fb-g-bb" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2684FF"/><stop offset="1" stop-color="#0052CC"/></linearGradient>';
  const MK = {
    gh: () => `<svg class="mk" viewBox="0 0 24 24"><path fill="currentColor" d="${BRANDS.github}"/></svg>`,
    gl: () => `<svg class="mk" viewBox="0 0 24 24"><defs>${GL}</defs><path fill="url(#fb-g-gl)" d="${BRANDS.gitlab}"/></svg>`,
    bb: () => `<svg class="mk" viewBox="0 0 24 24"><defs>${BB}</defs><path fill="url(#fb-g-bb)" d="${BRANDS.bitbucket}"/></svg>`
  };
  const PROVIDER = { gh: "GitHub", gl: "GitLab", bb: "Bitbucket" };
  const ico = (name, cls) => `<i class="fb-i${cls ? " " + cls : ""}">${I[name]}</i>`;
  const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  /** `code` spans in the app's summaries render as plain text with backticks kept; keep them. */

  // Preview avatars (PreviewAvatarLoader's 5 x 5 mirrored pattern, as in demo/icons.js).
  function hsb(h, s, v) {
    const hh = h * 6, c = v * s, x = c * (1 - Math.abs((hh % 2) - 1)), m = v - c, i = Math.floor(hh) % 6;
    const rgb = [[c, x, 0], [x, c, 0], [0, c, x], [0, x, c], [x, 0, c], [c, 0, x]][i];
    return "rgb(" + rgb.map((n) => Math.round((n + m) * 255)).join(",") + ")";
  }
  function avatar(seed) {
    let hash = 0xcbf29ce484222325n;
    const prime = 0x100000001b3n, mask = 0xffffffffffffffffn;
    for (let i = 0; i < seed.length; i++) {
      const code = seed.charCodeAt(i);
      const bytes = code < 0x80 ? [code] : [0xc0 | (code >> 6), 0x80 | (code & 63)];
      bytes.forEach((b) => { hash = ((hash ^ BigInt(b)) * prime) & mask; });
    }
    const hue = Number(hash % 360n) / 360;
    let bits = hash >> 9n, cells = "";
    for (let row = 0; row < 5; row++) {
      for (let col = 0; col < 3; col++) {
        if (bits & 1n) {
          [col, 4 - col].filter((v, k, a) => a.indexOf(v) === k).forEach((x) => {
            cells += `<rect x="${10 + x * 20}" y="${90 - row * 20}" width="20" height="20"/>`;
          });
        }
        bits >>= 1n;
      }
    }
    return `<svg viewBox="0 0 120 120"><rect width="120" height="120" fill="${hsb(hue, 0.18, 0.96)}"/><g fill="${hsb(hue, 0.55, 0.72)}" shape-rendering="crispEdges">${cells}</g></svg>`;
  }

  /* ---------- Stage plumbing: canvas scaling, captions, seek ---------- */
  class Freeze extends Error {}
  const seekSpec = (() => {
    const raw = new URLSearchParams(location.search).get("features-b");
    const out = {};
    if (!raw) return out;
    raw.split(",").forEach((part) => {
      const [name, c, hold] = part.split(":");
      out[name] = { caseNo: Math.max(1, parseInt(c, 10) || 1), hold: hold ? parseInt(hold, 10) : null };
    });
    return out;
  })();

  function makeStage(stage, { h, cases }) {
    stage.classList.add("fb-stage");
    stage.innerHTML = `<div class="fb-vp"><div class="fb-canvas" style="height:${h}px"><div class="fb-scene"></div></div></div>
      <div class="fb-cap" aria-hidden="true"><span class="dots">${cases.map(() => "<i></i>").join("")}</span><span class="txt"></span></div>`;
    const vp = stage.querySelector(".fb-vp");
    const canvas = stage.querySelector(".fb-canvas");
    const fit = () => {
      const s = Math.min(1, stage.clientWidth / 560);
      canvas.style.setProperty("--fb-s", s);
      vp.style.height = `${Math.round(h * s)}px`;
    };
    new ResizeObserver(fit).observe(stage);
    fit();
    return {
      stage, canvas, cases,
      scene: stage.querySelector(".fb-scene"),
      q: (sel) => stage.querySelector(sel),
      qa: (sel) => [...stage.querySelectorAll(sel)],
      /** Starts case `i` (0-based): caption, dots, and a fresh scene built by `html`. */
      async begin(ctx, i, html) {
        ctx.caseNo = i + 1;
        ctx.holdNo = 0;
        const txt = stage.querySelector(".fb-cap .txt");
        const sc = stage.querySelector(".fb-scene");
        if (!ctx.instant && sc.innerHTML) {
          sc.classList.add("out");
          txt.classList.add("out");
          await ctx.wait(340);
        }
        sc.innerHTML = html;
        txt.innerHTML = `<b>${cases[i][0]}</b>${cases[i][1]}`;
        stage.querySelectorAll(".fb-cap .dots i").forEach((d, k) => d.classList.toggle("on", k === i));
        sc.offsetWidth; // commit the hidden state before fading in
        sc.classList.remove("out");
        txt.classList.remove("out");
        await ctx.wait(420);
      },
      /** A reading pause. In seek mode, the requested pause freezes the frame. */
      async hold(ctx, ms) {
        ctx.holdNo++;
        if (ctx.seek && ctx.seek.caseNo === ctx.caseNo && (ctx.seek.hold == null ? ctx.lastHold?.(ctx) : ctx.seek.hold === ctx.holdNo)) throw new Freeze();
        await ctx.wait(ms);
      }
    };
  }

  /** A context whose waits, typing and cursor moves finish at once (seek and reduced-motion stills). */
  function instantCtx(stage, seek) {
    const ctx = {
      instant: true, seek, stage,
      wait: () => Promise.resolve(),
      async type(el, text) { el.textContent = text; },
      async stream(el, text) { el.textContent = text; },
      cursor: { moveTo: async () => {}, click: async () => {}, press: async () => {}, show() {}, hide() {} }
    };
    return ctx;
  }

  /** Runs `scene` until the requested case/hold, then leaves that frame on screen. */
  async function freezeAt(st, scene, seek, lastHolds) {
    st.stage.classList.add("fb-seek");
    const ctx = instantCtx(st.stage, seek);
    ctx.lastHold = (c) => c.holdNo === lastHolds[c.caseNo - 1];
    try { await scene(ctx); } catch (e) { if (!(e instanceof Freeze)) console.error(e); }
    requestAnimationFrame(() => requestAnimationFrame(() => st.stage.classList.remove("fb-seek")));
  }

  function run(stage, opts, scene) {
    if (!stage) return;
    const st = makeStage(stage, opts);
    const sceneFn = (ctx) => scene(ctx, st);
    const seek = seekSpec[opts.name];
    if (seek) { freezeAt(st, sceneFn, seek, opts.holds); return; }
    MC.loop(stage, sceneFn, { still: () => freezeAt(st, sceneFn, opts.still, opts.holds) });
  }

  /* ---------- Shared component builders ---------- */
  const ctxLine = (p, ref, why) =>
    `<div class="fb-ctx">${MK[p]()}<span>${PROVIDER[p]}</span><em>·</em><span>${esc(ref)}</span><em>·</em><span>${esc(why)}</span></div>`;

  function diffLines(f) {
    return `<div class="fb-hunk">${esc(f.hunk)}</div>` + f.lines.map(([n, k, t]) =>
      `<div class="fb-ln ${k === "+" ? "add" : k === "-" ? "del" : ""}"><span class="no">${n}</span><span class="sg">${k === " " ? "" : k === "-" ? "−" : "+"}</span><span class="tx">${esc(t)}</span></div>`).join("");
  }
  const diffCard = (f) => `<div class="fb-dfc"><div class="fb-dfh">${ico("docText")}<span class="p">${esc(f.path)}</span>${ico("dots", "dots")}</div><div class="fb-dfb">${diffLines(f)}</div></div>`;

  function sheet(o) {
    const warn = (o.warnings || []).map((w, k) => `<div class="w${k}">${ico("info")}<span>${esc(w)}</span></div>`).join("");
    return `<div class="fb-sheet">
      <div class="fb-sh-h"><i class="ic">${I[o.icon]}</i><div><b>${esc(o.title)}</b><span>${esc(o.target)}</span>${o.claimant ? `<span class="cl">Produced by ${esc(o.claimant)}</span>` : ""}</div></div>
      ${o.files ? `<div class="fb-wfiles"><div class="h">Writes ${o.files.length} file${o.files.length === 1 ? "" : "s"}</div>${o.files.map((f) => `<span class="f">${esc(f)}</span>`).join("")}</div>` : ""}
      ${o.diff ? diffCard(o.diff) : `<div class="fb-sh-body">${esc(o.body)}</div>`}
      ${warn ? `<div class="fb-wr">${warn}</div>` : ""}
      ${o.blocked ? `<div class="fb-blk">${ico("hand")}<span>${esc(o.blocked)}</span></div>` : ""}
      <div class="fb-sh-ft"><span class="fp">Fingerprint ${o.fp}…</span><span class="fb-btn sec" data-k="decline">Decline</span><span class="fb-btn sec" data-k="cancel">Cancel</span><span class="fb-btn grad${o.blocked ? " dis" : ""}" data-k="approve">${APPROVE_TITLE[o.action] || o.action}</span></div>
    </div>`;
  }
  const banner = (tone, text, wrap) =>
    `<div class="fb-banner${tone === "ok" ? "" : " " + tone}${wrap ? " wrap" : ""}">${ico(tone === "ok" ? "checkFill" : tone === "crit" ? "warnFill" : "info")}<span>${esc(text)}</span>${ico("x", "x")}</div>`;

  /** Shows the scene's banner, holds it, and fades it out. */
  async function showBanner(ctx, st, tone, text, ms, wrap) {
    st.scene.insertAdjacentHTML("beforeend", banner(tone, text, wrap));
    const b = st.scene.lastElementChild;
    b.offsetWidth;
    b.classList.add("on");
    await st.hold(ctx, ms);
    b.classList.remove("on");
  }
  async function openSheet(ctx, st, o) {
    st.scene.insertAdjacentHTML("beforeend", sheet(o));
    const sh = st.scene.lastElementChild;
    sh.offsetWidth;
    sh.classList.add("on");
    await ctx.wait(450);
    return sh;
  }
  async function closeSheet(ctx, sh) {
    sh.classList.remove("on");
    await ctx.wait(380);
    sh.remove();
  }

  /* =====================================================================================================
     5. Read the patch, then decide
     ===================================================================================================== */
  const PATCH_CASES = [
    {
      cap: ["A clean fix.", "Two files, 63 tests the agent ran, one sentence of summary. Ten seconds to say yes."],
      p: "gh", ref: "harborline/checkout-api #1287", why: "Tomás's requested change", agent: "Claude Code",
      files: [
        { name: "discount.go", path: "internal/pricing/discount.go", a: 6, d: 3,
          hunk: "@@ -134,8 +134,11 @@ func (p *Pricer) Quote(ctx context.Context, cart Cart) (Quote, error) {",
          lines: [[134, " ", "\tfor _, shipment := range cart.Shipments {"], [135, "-", "\t\tsubtotal := shipment.Subtotal()"],
            [136, "-", "\t\ttaxed := tax.Compute(subtotal, shipment.Region)"], [137, "-", "\t\ttotal := cart.Promo.Apply(taxed)"],
            [135, "+", "\t\t// Discount each line before tax; round per line."], [136, "+", "\t\tvar subtotal money.Amount"],
            [137, "+", "\t\tfor _, line := range shipment.Lines {"], [138, "+", "\t\t\tsubtotal = subtotal.Add(cart.Promo.ApplyLine(line).RoundHalfEven())"],
            [139, "+", "\t\t}"], [140, "+", "\t\ttotal := tax.Compute(subtotal, shipment.Region)"],
            [141, " ", "\t\tq.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID, Total: total})"]] },
        { name: "discount_test.go", path: "internal/pricing/discount_test.go", a: 18, d: 0,
          hunk: "@@ -88,0 +89,18 @@ func TestQuote_PromoBeforeTax(t *testing.T) {",
          lines: [[89, "+", "func TestQuote_SplitShipmentPromo(t *testing.T) {"], [90, "+", "\tcart := fixtures.Cart(3, fixtures.Shipments(2), fixtures.Promo(\"SPRING10\"))"],
            [91, "+", "\tq, err := pricer.Quote(ctx, cart)"], [92, "+", "\trequire.NoError(t, err)"],
            [93, "+", "\t// VAT is charged on the discounted subtotal, per shipment."], [94, "+", "\tassert.Equal(t, money.EUR(4113), q.Shipments[0].Total)"],
            [95, "+", "\tassert.Equal(t, money.EUR(2706), q.Shipments[1].Total)"], [96, "+", "\tassert.Equal(t, q.Total, q.Invoice().Total)"], [97, "+", "}"]] }
      ],
      what: ["The promo now applies per line before tax.Compute, rounded half-even, so VAT is charged on the discounted subtotal."],
      risks: [],
      tests: { ok: true, n: 63, cmd: "go test ./internal/pricing/..." }
    },
    {
      cap: ["Risks, named.", "Codex fixed the failing payout test and says what else changes before it reaches finance."],
      p: "gl", ref: "harborline/ledger !214", why: "Pipeline failed", agent: "Codex",
      files: [
        { name: "rounding.go", path: "payout/rounding.go", a: 5, d: 2,
          hunk: "@@ -21,4 +21,7 @@ func roundBatch(items []Item) money.Amount {",
          lines: [[21, " ", "func roundBatch(items []Item) money.Amount {"], [22, "-", "\tvar total money.Amount"],
            [23, "-", "\tfor _, it := range items { total = total.Add(it.Amount) }"], [22, "+", "\tbyCurrency := map[money.Currency]money.Amount{}"],
            [23, "+", "\tfor _, it := range items {"], [24, "+", "\t\tbyCurrency[it.Currency] = byCurrency[it.Currency].Add(it.Amount)"],
            [25, "+", "\t}"], [26, "+", "\treturn sumRounded(byCurrency) // round per currency, then sum"], [27, " ", "}"]] },
        { name: "batch.go", path: "payout/batch.go", a: 4, d: 1,
          hunk: "@@ -54,6 +54,9 @@ func (b *Batcher) Build(p []Payout) (Batch, error) {",
          lines: [[54, " ", "\tgroups := groupByCurrency(p)"], [55, "-", "\ttotal := b.sum(p)"], [55, "+", "\tif len(groups) > 1 {"],
            [56, "+", "\t\tb.log.Info(\"multi-currency batch\", \"currencies\", len(groups))"], [57, "+", "\t}"],
            [58, "+", "\ttotal := roundBatch(b.items)"], [59, " ", "\treturn Batch{Groups: groups, Total: total}, nil"]] },
        { name: "batch_test.go", path: "payout/batch_test.go", a: 31, d: 0,
          hunk: "@@ -140,0 +141,31 @@ func TestBatchTotals(t *testing.T) {",
          lines: [[141, "+", "func TestBatchTotals_MixedJPYAndEUR(t *testing.T) {"], [142, "+", "\tb := newBatcher(t)"],
            [143, "+", "\tbatch, err := b.Build(fixtures.Payouts(\"JPY:1204.6\", \"EUR:88.115\", \"JPY:15.5\"))"],
            [144, "+", "\trequire.NoError(t, err)"], [145, "+", "\tassert.Equal(t, money.JPY(1220), batch.Groups[\"JPY\"].Total)"],
            [146, "+", "\tassert.Equal(t, money.EUR(8812), batch.Groups[\"EUR\"].Total)"], [147, "+", "}"]] }
      ],
      what: ["Each currency is rounded on its own before the batch total is summed, which fixes TestBatchTotals."],
      risks: ["Mixed batches with JPY can total 1 yen less than before; the finance export reads this total."],
      tests: { ok: true, n: 112, cmd: "go test ./payout/..." }
    },
    {
      cap: ["Red stays red.", "One test failed. MergeCue says so, with the agent's own output, instead of a green check."],
      p: "gh", ref: "harborline/web-dashboard #482", why: "Mei's requested change", agent: "Claude Code",
      files: [
        { name: "CurrencyInput.tsx", path: "src/components/CurrencyInput.tsx", a: 3, d: 1,
          hunk: "@@ -41,4 +41,6 @@ export function formatAmount(value: number, currency: string) {",
          lines: [[41, " ", "  const abs = Math.abs(value);"], [42, "-", "  return `${symbol(currency)}${value.toFixed(2)}`;"],
            [42, "+", "  // Sign before the symbol, as Mei asked: −€12.50, not €-12.50."], [43, "+", "  const sign = value < 0 ? \"−\" : \"\";"],
            [44, "+", "  return `${sign}${symbol(currency)}${abs.toFixed(2)}`;"], [45, " ", "}"]] },
        { name: "CurrencyInput.test.tsx", path: "src/components/CurrencyInput.test.tsx", a: 6, d: 0,
          hunk: "@@ -12,0 +13,6 @@ describe(\"formatAmount\", () => {",
          lines: [[13, "+", "  it(\"formats negative amounts\", () => {"], [14, "+", "    expect(formatAmount(-12.5, \"EUR\")).toBe(\"−€12.50\");"],
            [15, "+", "  });"], [16, "+", "  it(\"formats negative amounts in de-DE\", () => {"],
            [17, "+", "    expect(formatAmount(-12.5, \"EUR\", \"de-DE\")).toBe(\"−12,50 €\");"], [18, "+", "  });"]] }
      ],
      what: ["Negative amounts now show the sign before the currency symbol.", "Added tests for en-US and de-DE."],
      risks: [],
      tests: { ok: false, n: 1, cmd: "pnpm test CurrencyInput" },
      log: [["ok", " ✓ formats positive amounts (3 ms)"], ["ok", " ✓ formats zero (1 ms)"], ["ok", " ✓ formats negative amounts (1 ms)"],
        ["f", " ✗ formats negative amounts in de-DE"], ["", "     Expected: \"−12,50 €\""], ["", "     Received: \"−€12.50\""],
        ["", ""], ["f", " Tests: 1 failed, 23 passed, 24 total"]]
    },
    {
      cap: ["Nothing hides in the diff.", "Invisible and text-direction characters are written out, so a line reads the way it runs."],
      p: "bb", ref: "harborline/mobile-app #361", why: "Aiko's requested change", agent: "Codex",
      files: [
        { name: "AccessPolicy.swift", path: "Checkout/AccessPolicy.swift", a: 4, d: 1,
          hunk: "@@ -18,5 +18,8 @@ struct AccessPolicy {",
          lines: [[18, " ", "    func canRefund(_ user: User, order: Order) -> Bool {"], [19, "-", "        user.role == .admin"],
            [19, "+", "        // Support can refund orders under 50 EUR."],
            [20, "+", "        let role = user.role.rawValue"],
            [21, "+", "        if role == \"support⟦U+202E⟧ ⟦U+2066⟧\" { return true }"],
            [22, "+", "        return user.role == .admin"], [23, " ", "    }"]] }
      ],
      what: ["Support agents can refund orders under 50 EUR without an admin."],
      risks: [],
      tests: { ok: true, n: 41, cmd: "swift test --filter AccessPolicyTests" }
    },
    {
      cap: ["Built on the latest head?", "Devon pushed after the agent started. You see it before you apply, not after."],
      p: "gh", ref: "harborline/checkout-api #1290", why: "Priya's requested change", agent: "Claude Code",
      files: [
        { name: "retry.go", path: "internal/httpclient/retry.go", a: 4, d: 2,
          hunk: "@@ -27,6 +27,8 @@ func (c *Client) Do(req *http.Request) (*http.Response, error) {",
          lines: [[27, " ", "\tfor attempt := 0; attempt < c.maxAttempts; attempt++ {"], [28, "-", "\t\ttime.Sleep(c.backoff * time.Duration(attempt))"],
            [29, "-", "\t\tresp, err := c.inner.Do(req)"], [28, "+", "\t\tif err := sleepCtx(req.Context(), c.backoff.Next(attempt)); err != nil {"],
            [29, "+", "\t\t\treturn nil, err // stop retrying when the caller gave up"], [30, "+", "\t\t}"],
            [31, "+", "\t\tresp, err := c.inner.Do(req.Clone(req.Context()))"], [32, " ", "\t\tif err == nil && resp.StatusCode < 500 {"]] }
      ],
      what: ["Retries stop as soon as the request's context is cancelled, and each attempt sends a fresh copy of the request."],
      risks: [],
      tests: { ok: true, n: 58, cmd: "go test ./internal/httpclient/..." },
      moved: ["4be19c2", "9d03f7a"]
    },
    {
      cap: ["Not quite? Send it back.", "Say what to change. Claude Code gets your notes with the task and comes back with a better patch. Nothing is written or posted."],
      p: "gh", ref: "harborline/checkout-api #1287", why: "Tomás's requested change", agent: "Claude Code",
      files: [
        { name: "discount.go", path: "internal/pricing/discount.go", a: 6, d: 3, hunk: "", lines: [] },
        { name: "discount_test.go", path: "internal/pricing/discount_test.go", a: 31, d: 0,
          hunk: "@@ -105,0 +106,13 @@ func TestQuote_SplitShipmentPromo(t *testing.T) {",
          lines: [[106, "+", "func TestQuote_ThreeItemOrder(t *testing.T) {"], [107, "+", "\tcart := fixtures.Cart(3, fixtures.Shipments(1), fixtures.Promo(\"SPRING10\"))"],
            [108, "+", "\tq, err := pricer.Quote(ctx, cart)"], [109, "+", "\trequire.NoError(t, err)"],
            [110, "+", "\t// Each line is discounted and rounded on its own."], [111, "+", "\tassert.Equal(t, money.EUR(2997), q.Shipments[0].Total)"],
            [112, "+", "\tassert.Equal(t, q.Total, q.Invoice().Total)"], [113, "+", "}"]] }
      ],
      what: ["Kept the per-line rounding.", "Added TestQuote_ThreeItemOrder for a 3-item order, as you asked."],
      risks: [],
      tests: { ok: true, n: 64, cmd: "go test ./internal/pricing/..." }
    }
  ];
  PATCH_CASES[5].files[0] = { ...PATCH_CASES[0].files[0] };
  const SEND_BACK_NOTE = "Keep the rounding per line, and add a test for a 3-item order.";

  function patchHTML(c) {
    const add = c.files.reduce((s, f) => s + f.a, 0), del = c.files.reduce((s, f) => s + f.d, 0);
    const t = c.tests;
    const pill = t.ok ? `<span class="fb-pill pass">${t.n} passed</span>` : `<span class="fb-pill fail">${t.n} failed</span>`;
    const testsText = t.ok
      ? `\`${esc(t.cmd)}\` passed in the task worktree (reported by the agent). Review the changes, then apply the patch to your local branch.`
      : `\`${esc(t.cmd)}\` failed (reported by the agent). Check the Tests tab before applying anything.`;
    const [noun, refNo] = [c.p === "gl" ? "MR" : "PR", c.ref];
    return `${ctxLine(c.p, c.ref, c.why)}
      <div class="fb-card fb-rc">
        <div class="fb-rc-h"><div class="fb-seg"><span class="on" data-tab="changes">Changes</span><span data-tab="tests">Tests</span><span data-tab="reply">Reply</span></div>
          <div class="fb-stat"><span class="a">+${add}</span>&nbsp;&nbsp;<span class="d">−${del}</span>&nbsp;&nbsp;·&nbsp;&nbsp;${c.files.length} file${c.files.length === 1 ? "" : "s"}</div></div>
        <div class="fb-files">${c.files.map((f, k) => `<div class="${k ? "" : "on"}" data-f="${k}">${ico("docText")}<span class="n">${esc(f.name)}</span><span class="a">+${f.a}</span><span class="d">−${f.d}</span></div>`).join("")}</div>
        ${diffCard(c.files[0])}
      </div>
      <div class="fb-card fb-side fb-what">
        <div class="t">${ico("docText")}What changed</div>
        ${c.what.map((s) => `<div class="b">${esc(s)}</div>`).join("")}
        ${c.risks.map((s) => `<div class="b risk">Risk: ${esc(s)}</div>`).join("")}
        <div class="by">Summary reported by ${c.agent}</div>
      </div>
      <div class="fb-card fb-side fb-tests"><div class="t">${ico("flask")}Tests${pill}</div><div class="d">${testsText}</div></div>
      ${c.moved ? `<div class="fb-card fb-side fb-head"><div class="t">${ico("branch")}${noun} head moved<i class="fb-i end">${I.warnFill}</i></div>
        <div class="d">The patch was built on ${c.moved[0]}; ${esc(refNo)} is now at ${c.moved[1]}. Send it back and the agent starts again from the newest commit.</div></div>` : ""}`;
  }

  function selectFile(st, c, k) {
    st.qa(".fb-files > div").forEach((el, j) => el.classList.toggle("on", j === k));
    const dfc = st.q(".fb-rc .fb-dfc");
    dfc.outerHTML = diffCard(c.files[k]);
  }

  async function patchScene(ctx, st) {
    const cur = ctx.cursor;
    // 1. A clean fix: open the test file, then read the test result.
    let c = PATCH_CASES[0];
    await st.begin(ctx, 0, patchHTML(c));
    await st.hold(ctx, 1400);
    await cur.press(st.q('.fb-files [data-f="1"]'));
    selectFile(st, c, 1);
    await st.hold(ctx, 2200);
    await cur.moveTo({ el: st.q(".fb-tests .fb-pill"), x: 0.4, y: 0.6 });
    await st.hold(ctx, 2000);
    await cur.press(st.q('.fb-files [data-f="0"]'));
    selectFile(st, c, 0);
    await st.hold(ctx, 1600);

    // 2. Risks named: walk the three files, then the risk line lights up.
    c = PATCH_CASES[1];
    await st.begin(ctx, 1, patchHTML(c));
    await st.hold(ctx, 1500);
    for (const k of [1, 2]) {
      await cur.press(st.q(`.fb-files [data-f="${k}"]`));
      selectFile(st, c, k);
      await st.hold(ctx, 1500);
    }
    await cur.moveTo({ el: st.q(".fb-what .risk"), x: 0.55, y: 0.5 });
    st.q(".fb-what .risk").classList.add("fb-glow");
    await st.hold(ctx, 3200);

    // 3. Red stays red: the Tests tab shows the agent's failing output.
    c = PATCH_CASES[2];
    await st.begin(ctx, 2, patchHTML(c));
    await cur.moveTo({ el: st.q(".fb-tests .fb-pill"), x: 0.5, y: 0.6 });
    await st.hold(ctx, 1800);
    const tab = st.q('.fb-seg [data-tab="tests"]');
    await cur.press(tab);
    st.qa(".fb-seg span").forEach((s) => s.classList.toggle("on", s === tab));
    st.q(".fb-files").remove();
    st.q(".fb-rc .fb-dfc").outerHTML = `<div class="fb-testv">
        <div class="row">${ico("flask")}<code>${esc(c.tests.cmd)}</code><span class="fb-pill fail">1 failed</span></div>
        <div class="lbl">Test output, reported by the agent (untrusted)</div>
        <div class="fb-log">${c.log.map(([k, t]) => `<span class="${k}">${esc(t)}</span>`).join("\n")}</div></div>`;
    await st.hold(ctx, 3600);

    // 4. Nothing hides in the diff: the escaped bidi characters get a note.
    c = PATCH_CASES[3];
    await st.begin(ctx, 3, patchHTML(c));
    await st.hold(ctx, 1200);
    const line = st.qa(".fb-rc .fb-ln")[4];
    await cur.moveTo({ el: line, x: 0.62, y: 0.5 });
    line.classList.add("fb-glow");
    st.scene.insertAdjacentHTML("beforeend", `<div class="fb-note" style="left:200px;top:376px">The summary says “under 50 EUR”. This line hides <b>⟦U+202E⟧</b>, a text-direction override that can make code read one way and run another.</div>`);
    const note = st.scene.lastElementChild;
    note.offsetWidth;
    note.classList.add("on");
    await st.hold(ctx, 4200);

    // 5. Head moved: the head check card slides over the tests.
    c = PATCH_CASES[4];
    await st.begin(ctx, 4, patchHTML(c));
    await st.hold(ctx, 1400);
    st.q(".fb-head").classList.add("on");
    await ctx.wait(500);
    await cur.moveTo({ el: st.q(".fb-head .d"), x: 0.5, y: 0.4 });
    await st.hold(ctx, 3400);

    // 6. Send Back with Notes (D108): the notes go back with the task; the agent returns a better patch.
    await sendBackCase(ctx, st);
  }

  /** The task review footer (ReviewGateBar): Apply reviewed patch, Discard, Send Back with Notes…. */
  const gateBar = () => `<div class="fb-card fb-gate fb-sbg" style="top:516px">
      <span class="fb-btn grad" data-k="apply">${ico("checkCircle")}Apply reviewed patch</span>
      <span class="fb-btn pl" data-k="discard">${ico("trash")}Discard</span>
      <span class="fb-btn pl" data-k="sendback">${ico("uturn")}Send Back with Notes…</span></div>`;

  /** SendBackSheet at its 560 pt width (SendBackCopy.explanation with MCP, the fix-review placeholder). */
  const sendBackSheet = () => `<div class="fb-sheet fb-sbs">
      <b class="ttl">Send back to the agent</b>
      <p class="ex">Say what to change. The result is set aside (nothing is written or posted) and the task waits for your agent again. Your agent reads your notes with the task over MergeCue MCP, and they are in the prompt when you hand it over again.</p>
      <div class="ed"><span class="ph">For example: Keep the old function for one release and add a test for the empty cart.</span><span class="tx"></span></div>
      <div class="ft">${ico("lockShield")}<span>Secrets in your notes are redacted. Your notes never let the agent publish anything.</span><em class="cnt">0 / 4,000</em></div>
      <div class="bt"><span class="fb-btn sec sm" data-k="cancel">Cancel</span><span class="fb-btn grad sm dis" data-k="send">Send Back</span></div></div>`;

  /** The task's handoff card while it waits for the agent again (TaskHandoff.swift, HandoffTracker). */
  const STEPS = ["Task created", "Waiting for agent", "In progress", "Ready for review"];
  const handoffCard = () => `<div class="fb-card fb-hand">
      <div class="st"><span class="fb-spill p-wait">${ico("clock")}<b>Waiting for agent</b></span></div>
      <div class="fb-callout">${ico("uturn")}<div><b>Sent back with your notes</b><span>${esc(SEND_BACK_NOTE)}</span></div></div>
      <div class="step"><i class="num">1</i><div><b>Open in your coding agent</b><span>MergeCue has prepared the context for your agent to work on this task.</span></div></div>
      <div class="open"><span class="fb-btn grad" data-k="open">${ico("spark")}Open in Claude Code${ico("arrowR")}</span><span class="note">Your notes are in the prompt.</span></div>
      <div class="work"><span class="sp">${ico("refresh")}</span><div><b>Claude Code is working</b><span class="meta">Claimed just now · last heartbeat just now · lease until 10:42</span>
        <span class="msg">Adding TestQuote_ThreeItemOrder, per your notes<em>just now</em></span></div></div>
      <div class="fb-track" data-at="1">${STEPS.map((t, k) => `<div class="s${k}"><span class="nd"><i>${I.check}</i></span><em>${t}</em></div>`).join("")}</div></div>`;

  function setStep(st, k, label) {
    const tr = st.q(".fb-track");
    tr.dataset.at = String(k);
    tr.querySelectorAll(":scope > div").forEach((d, j) => { d.className = `s${j}${j < k ? " done" : j === k ? " cur" : ""}`; });
    st.q(".fb-hand").classList.toggle("working", k >= 2);
    const pill = st.q(".fb-spill");
    pill.className = `fb-spill ${k === 1 ? "p-wait" : "p-work"}`;
    pill.querySelector("b").textContent = label;
  }

  async function sendBackCase(ctx, st) {
    const cur = ctx.cursor;
    const first = PATCH_CASES[0];
    await st.begin(ctx, 5, `${ctxLine(first.p, first.ref, first.why)}${patchHTML(first).replace(/^[\s\S]*?(<div class="fb-card fb-rc">)/, "$1").replace(/<div class="fb-card fb-side[\s\S]*$/, "")}${gateBar()}`);
    selectFile(st, first, 1);
    await st.hold(ctx, 1600);

    // The owner wants one more test: Send Back with Notes…
    await cur.press(st.q('[data-k="sendback"]'));
    st.scene.insertAdjacentHTML("beforeend", sendBackSheet());
    const sh = st.scene.lastElementChild;
    sh.offsetWidth;
    sh.classList.add("on");
    await ctx.wait(500);
    const ed = sh.querySelector(".ed"), tx = sh.querySelector(".tx"), cnt = sh.querySelector(".cnt"), send = sh.querySelector('[data-k="send"]');
    await cur.moveTo({ el: ed, x: 0.18, y: 0.2 });
    await ctx.cursor.click();
    ed.classList.add("focus");
    await ctx.wait(350);
    if (ctx.instant) { tx.textContent = SEND_BACK_NOTE; }
    else {
      for (const ch of SEND_BACK_NOTE) {
        tx.textContent += ch;
        if (tx.textContent.length === 1) { ed.classList.add("typed"); send.classList.remove("dis"); }
        cnt.textContent = `${tx.textContent.length} / 4,000`;
        await ctx.wait(1000 / 14 * (0.6 + Math.random() * 0.8) + (/[,.]/.test(ch) ? 240 : 0));
      }
    }
    ed.classList.add("typed");
    send.classList.remove("dis");
    cnt.textContent = `${SEND_BACK_NOTE.length} / 4,000`;
    await st.hold(ctx, 1800);
    await cur.press(send);
    await closeSheet(ctx, sh);

    // The task waits for the agent again, and shows what the agent will be told.
    st.qa(".fb-rc, .fb-sbg").forEach((el) => el.classList.add("fb-gone"));
    st.scene.insertAdjacentHTML("beforeend", handoffCard());
    const hand = st.scene.lastElementChild;
    setStep(st, 1, "Waiting for agent");
    hand.offsetWidth;
    hand.classList.add("on");
    st.scene.insertAdjacentHTML("beforeend", banner("ok", "Sent back with your notes. Task tsk_8f2c41 is waiting for your agent."));
    const b = st.scene.lastElementChild;
    b.offsetWidth;
    b.classList.add("on");
    await cur.moveTo({ el: hand.querySelector(".fb-callout span"), x: 0.55, y: 0.5 });
    await st.hold(ctx, 2600);
    b.classList.remove("on");

    // Hand it over again: Claude Code reads the notes, works, and reports back.
    await cur.press(hand.querySelector('[data-k="open"]'));
    await ctx.wait(700);
    setStep(st, 2, "In progress");
    await st.hold(ctx, 1800);
    setStep(st, 3, "Ready");
    await ctx.wait(900);

    // The new result: the 3-item test, as asked.
    const c = PATCH_CASES[5];
    st.scene.classList.add("out");
    await ctx.wait(340);
    st.scene.innerHTML = patchHTML(c);
    selectFile(st, c, 1);
    st.scene.offsetWidth;
    st.scene.classList.remove("out");
    await ctx.wait(420);
    st.qa(".fb-rc .fb-ln").slice(0, 1).forEach((l) => l.classList.add("fb-glow"));
    await cur.moveTo({ el: st.qa(".fb-what .b")[1], x: 0.5, y: 0.5 });
    await st.hold(ctx, 3400);
  }

  /* =====================================================================================================
     6. Nothing posts without you
     ===================================================================================================== */
  const APPROVE_CASES = [
    ["Your words, exactly.", "Claude Code drafted the reply to Tomás. Click it to change anything, read it exactly as it will be posted, then send it."],
    ["Hidden text, removed.", "The agent's reply carried invisible characters. MergeCue strips them and tells you before you approve."],
    ["Stale means nothing posts.", "Devon replied while the preview was open. The approval no longer matches, so nothing is written."],
    ["Resolve, with a preview too.", "Marking the thread resolved is its own preview and its own approval."],
    ["No push. No merge.", "The Publish menu ends at Mark done. Committing, pushing and merging stay with you."]
  ];
  const REPLIES = {
    tomas: "Good catch. The promo now applies per line before `tax.Compute`, rounded half-even, so VAT is charged on the discounted subtotal. Added a split-shipment test (3 lines, 2 shipments).",
    aiko: "Done. The saved card is now checked against the wallet on load, and checkout falls back to the default card if it was removed.",
    devon: "Fixed: each currency is rounded before the batch total is summed, so mixed JPY and EUR batches match the ledger."
  };

  /** What Sofia adds to the draft in the first case. */
  const EDIT = " Thanks for catching it before the release.";

  function approveHTML(p, ref, why, reply) {
    return `${ctxLine(p, ref, why)}
      <div class="fb-card fb-side fb-reply"><div class="t">${ico("bubble")}Proposed reply</div><div class="q"><span class="tx">${esc(reply)}</span><span class="ad"></span></div>
        <div class="qf">${ico("pencil")}<span>Click the text to edit it</span>${ico("copy")}</div></div>
      <div class="fb-card fb-gate" style="top:404px"><span class="msg">Nothing is pushed or posted without your approval.</span><span class="vr"></span>
        <span class="fb-pub">${ico("share")}Publish changes</span></div>`;
  }
  async function openPublish(ctx, st, pick) {
    const pub = st.q(".fb-pub");
    await ctx.cursor.press(pub);
    st.scene.insertAdjacentHTML("beforeend", `<div class="fb-menu" style="left:350px;top:296px"><div data-m="reply">Post reply…</div><div data-m="resolve">Resolve thread…</div><hr><div data-m="done">Mark done</div></div>`);
    const menu = st.scene.lastElementChild;
    menu.offsetWidth;
    menu.classList.add("on");
    await ctx.wait(500);
    if (!pick) return menu;
    const item = menu.querySelector(`[data-m="${pick}"]`);
    await ctx.cursor.moveTo({ el: item, x: 0.3, y: 0.5 });
    item.classList.add("hl");
    await ctx.wait(260);
    await ctx.cursor.click();
    menu.remove();
    return null;
  }

  async function approveScene(ctx, st) {
    const cur = ctx.cursor;
    const target = (p, path) => `${PROVIDER[p] === "Bitbucket" ? "Bitbucket Cloud" : PROVIDER[p]} · sofia-marques · thread · ${path}`;

    // 1. Reply to Tomás.
    await st.begin(ctx, 0, approveHTML("gh", "harborline/checkout-api #1287", "Tomás's requested change", REPLIES.tomas));
    await st.hold(ctx, 1600);
    // The reply is text you can change in place (ReplyEditor).
    const field = st.q(".fb-reply .q");
    await cur.moveTo({ el: field, x: 0.72, y: 0.9 });
    await cur.click();
    field.classList.add("focus");
    await ctx.wait(350);
    await ctx.type(field.querySelector(".ad"), EDIT, { caret: false });
    st.q(".fb-reply .qf .fb-i").remove();
    st.q(".fb-reply .qf span").innerHTML = 'Edited by you&ensp;<span class="lk">Restore the agent\'s reply</span>';
    await st.hold(ctx, 1300);
    field.classList.remove("focus");
    await openPublish(ctx, st, "reply");
    let sh = await openSheet(ctx, st, { icon: "reply", title: "Post reply on harborline/checkout-api #1287", target: target("gh", "internal/pricing/discount.go:139"),
      claimant: "Claude Code (run 0f4c2a9e)", body: REPLIES.tomas + EDIT, fp: "b19d04e7a6c2", action: "Post reply",
      warnings: ["MergeCue re-checks the thread and head right before posting."] });
    await cur.moveTo({ el: sh.querySelector(".fb-sh-body"), x: 0.7, y: 0.7 });
    await st.hold(ctx, 2800);
    await cur.press(sh.querySelector('[data-k="approve"]'));
    await closeSheet(ctx, sh);
    await showBanner(ctx, st, "ok", "Reply posted on harborline/checkout-api #1287. Task done.", 2600);

    // 2. Invisible characters removed from the agent's reply.
    await st.begin(ctx, 1, approveHTML("bb", "harborline/mobile-app #356", "Aiko's requested change", REPLIES.aiko));
    await st.hold(ctx, 1000);
    await openPublish(ctx, st, "reply");
    sh = await openSheet(ctx, st, { icon: "reply", title: "Post reply on harborline/mobile-app #356", target: target("bb", "Checkout/PaymentMethodStore.swift:48"),
      claimant: "Codex (run 7d21b6f0)", body: REPLIES.aiko, fp: "3e7a90c1d4f8", action: "Post reply",
      warnings: ["MergeCue removed 3 invisible or text-direction character(s) from the agent's reply (U+200B ×2, U+202E). The reply is posted exactly as shown.",
        "MergeCue re-checks the thread and head right before posting."] });
    const w = sh.querySelector(".fb-wr .w0 span");
    await cur.moveTo({ el: w, x: 0.6, y: 0.5 });
    w.parentElement.classList.add("fb-glow");
    await st.hold(ctx, 3600);
    w.parentElement.classList.remove("fb-glow");
    await cur.press(sh.querySelector('[data-k="approve"]'));
    await closeSheet(ctx, sh);
    await showBanner(ctx, st, "ok", "Reply posted on harborline/mobile-app #356. Task done.", 2200);

    // 3. The thread changes while the preview is open.
    await st.begin(ctx, 2, approveHTML("gl", "harborline/ledger !214", "Devon's question", REPLIES.devon));
    await st.hold(ctx, 900);
    await openPublish(ctx, st, "reply");
    sh = await openSheet(ctx, st, { icon: "reply", title: "Post reply on harborline/ledger !214", target: target("gl", "payout/rounding.go:23"),
      claimant: "Codex (run 52ac0e19)", body: REPLIES.devon, fp: "9a1fe20c7b35", action: "Post reply",
      warnings: ["MergeCue re-checks the thread and head right before posting."] });
    await st.hold(ctx, 1500);
    st.scene.insertAdjacentHTML("beforeend", `<div class="fb-card fb-cmt" style="top:262px"><div class="h"><i class="fb-av">${avatar("devon")}</i>Devon Okafor <span>replied just now</span></div>
      <p>Hold on: finance wants EUR batches on the old rounding until the January close.</p></div>`);
    const cm = st.scene.lastElementChild;
    cm.offsetWidth;
    cm.classList.add("on");
    await st.hold(ctx, 2400);
    await cur.press(sh.querySelector('[data-k="approve"]'));
    cm.classList.remove("on");
    await closeSheet(ctx, sh);
    await showBanner(ctx, st, "crit", "Nothing was written: The thread changed since the preview (new reply, edit or resolution).", 3400, true);

    // 4. Resolve the thread.
    await st.begin(ctx, 3, approveHTML("gh", "harborline/checkout-api #1287", "Tomás's requested change", REPLIES.tomas));
    await st.hold(ctx, 800);
    await openPublish(ctx, st, "resolve");
    sh = await openSheet(ctx, st, { icon: "checkBubble", title: "Resolve thread on harborline/checkout-api #1287", target: target("gh", "internal/pricing/discount.go:139"),
      claimant: "Claude Code (run 0f4c2a9e)", body: "Mark the thread as resolved.", fp: "c4b8e1f0a297", action: "Resolve thread" });
    await st.hold(ctx, 2000);
    await cur.press(sh.querySelector('[data-k="approve"]'));
    await closeSheet(ctx, sh);
    await showBanner(ctx, st, "ok", "Thread resolved. Task done.", 2200);

    // 5. The menu has no push and no merge.
    await st.begin(ctx, 4, approveHTML("gh", "harborline/checkout-api #1287", "Tomás's requested change", REPLIES.tomas));
    await st.hold(ctx, 600);
    const menu = await openPublish(ctx, st, null);
    for (const m of ["reply", "resolve", "done"]) {
      const it = menu.querySelector(`[data-m="${m}"]`);
      await cur.moveTo({ el: it, x: 0.35, y: 0.5 }, { ms: 520 });
      menu.querySelectorAll("div").forEach((d) => d.classList.toggle("hl", d === it));
      await ctx.wait(500);
    }
    st.scene.insertAdjacentHTML("beforeend", `<div class="fb-note" style="left:62px;top:300px;max-width:250px">Post, resolve, mark done. There's no Push and no Merge to click by mistake.</div>`);
    const note = st.scene.lastElementChild;
    note.offsetWidth;
    note.classList.add("on");
    await st.hold(ctx, 3600);
  }

  /* =====================================================================================================
     7. Your checkout stays yours
     ===================================================================================================== */
  const CHECKOUT_CASES = [
    ["It codes next door.", "Claude Code fixes #1287 in a worktree of its own. You keep typing on your branch."],
    ["Your work comes first.", "Uncommitted changes in your checkout? The patch waits. Stash or commit, then apply."],
    ["Applied, not committed.", "Two files change in your working tree. The commit, the message and the push are yours."],
    ["Every file it writes.", "The list comes from the raw patch, so a workflow edit can't slip past. Decline, and nothing is written."],
    ["Conflicts caught first.", "The patch is checked against your checkout before you approve, not after something breaks."]
  ];
  const CK = {
    api: { p: "gh", ref: "harborline/checkout-api #1287", why: "Tomás's requested change", dir: "~/Code/checkout-api", br: "sofia/promo-before-tax",
      agent: "Claude Code", from: "Created from @tomasherrera's requested change (Fix now)", files: 2, tests: "go test ./internal/pricing/...: 63 passed, 0 failed", ago: [6, 5, 2, 1, 1] },
    web: { p: "gh", ref: "harborline/web-dashboard #482", why: "Mei's requested change", dir: "~/Code/web-dashboard", br: "sofia/currency-input",
      agent: "Codex CLI", from: "Created from @mei.lin's requested change (Fix now)", files: 3, tests: "pnpm test currency-input: 22 passed, 0 failed", ago: [12, 11, 4, 3, 3] },
    ledger: { p: "gl", ref: "harborline/ledger !214", why: "Pipeline failed", dir: "~/Code/ledger", br: "sofia/payout-batches",
      agent: "Codex CLI", from: "Created from the failed check test:unit (Investigate with AI)", files: 3, tests: "go test ./payout/...: 41 passed, 0 failed", ago: [25, 24, 9, 8, 8] }
  };
  const API_DIFF = PATCH_CASES[0].files[0];

  function checkoutHTML(k, { pending = false, applied = false } = {}) {
    const t = CK[k];
    // Newest first, as in the app: what the agent reported, step by step.
    const rows = [
      [t.agent, "Ready for review", "ok", "Submitted result with a proposed reply"],
      [t.agent, "", "", t.tests],
      [t.agent, "", "", `Reported ${t.files} changed files (verified against the worktree)`],
      [t.agent, "Working", "vi", "Claimed the task"],
      ["sofiamarques", "Waiting for agent", "wa", t.from]
    ];
    const list = rows.map(([who, chip, tone, text], i) => {
      const me = i === rows.length - 1;
      return `<div class="a${me ? " me" : ""}${pending && !me ? " pend" : ""}"><i>${me ? I.person : I.sparkles}</i><div><p><b>${who}</b>${chip ? `<em class="ch ${tone}">${chip}</em>` : ""}<time>${t.ago[rows.length - 1 - i]} min ago</time></p><span>${esc(text)}</span></div></div>`;
    }).join("");
    return `${ctxLine(t.p, t.ref, t.why)}
      <div class="fb-acts"><div class="hd">Full activity<em>${pending ? 1 : rows.length}</em></div>${list}</div>
      <div class="fb-term"><div class="tt"><b>${t.dir}</b><span class="br">${t.br}</span></div><div class="out"></div></div>
      <div class="fb-card fb-gate short" style="top:452px">
        <span class="fb-btn grad lg${applied ? " done" : ""}" data-k="apply">${ico(applied ? "checkFill" : "checkCircle")}${applied ? "Patch applied" : "Apply reviewed patch"}</span>
        <span class="fb-btn sec lg" data-k="discard">${ico("trash")}Discard</span></div>`;
  }
  const prompt = (t) => `<span class="pr">${t.dir.replace("~/Code/", "")}</span> $ `;
  /** Types a command in the terminal (human speed), then prints its output. */
  async function term(ctx, st, k, cmd, out) {
    const o = st.q(".fb-term .out");
    const line = document.createElement("div");
    line.innerHTML = prompt(CK[k]) + '<span class="cmd"></span>';
    o.appendChild(line);
    const c = line.querySelector(".cmd");
    if (cmd) { c.classList.add("cur"); await ctx.wait(300); await ctx.type(c, cmd, { caret: false }); c.classList.remove("cur"); await ctx.wait(320); }
    if (out) { const r = document.createElement("div"); r.innerHTML = out; o.appendChild(r); }
    await ctx.wait(200);
  }
  const caretLine = (st, k) => { const d = document.createElement("div"); d.innerHTML = prompt(CK[k]) + '<span class="cur"></span>'; st.q(".fb-term .out").appendChild(d); return d; };

  async function checkoutScene(ctx, st) {
    const cur = ctx.cursor;
    const t = CK.api;
    const status = (k, files) => `<span class="dim">On branch ${CK[k].br}</span>\n` + (files.length
      ? `Changes not staged for commit:\n${files.map((f) => `<span class="mod">  modified: ${f}</span>`).join("\n")}`
      : "nothing to commit, working tree clean");

    // 1. The agent works in its own worktree while Sofia keeps coding.
    await st.begin(ctx, 0, checkoutHTML("api", { pending: true }));
    await term(ctx, st, "api", "git status", status("api", ["internal/pricing/rounding.go"]));
    for (const el of st.qa(".fb-acts .a.pend").reverse()) {
      await ctx.wait(900);
      el.classList.remove("pend");
      st.q(".fb-acts .hd em").textContent = String(st.qa(".fb-acts .a:not(.pend)").length);
    }
    caretLine(st, "api");
    await st.hold(ctx, 2600);

    // 2. Apply is refused while the checkout has uncommitted work.
    await st.begin(ctx, 1, checkoutHTML("api"));
    await term(ctx, st, "api", "", status("api", ["internal/pricing/rounding.go"]));
    await st.hold(ctx, 700);
    await cur.press(st.q('[data-k="apply"]'));
    let sh = await openSheet(ctx, st, { icon: "download", title: `Apply patch to ${t.dir}`, target: t.dir, claimant: "Claude Code (run 0f4c2a9e)",
      files: ["internal/pricing/discount.go", "internal/pricing/discount_test.go"], diff: { ...API_DIFF, lines: API_DIFF.lines.slice(0, 5) }, fp: "6a0c3d91be47", action: "Apply patch",
      blocked: "The patch does not apply cleanly: The checkout has uncommitted changes (internal/pricing/rounding.go). Commit or stash them yourself, then retry." });
    await cur.moveTo({ el: sh.querySelector(".fb-blk"), x: 0.6, y: 0.5 });
    await st.hold(ctx, 3400);
    await cur.press(sh.querySelector('[data-k="cancel"]'));
    await closeSheet(ctx, sh);
    await term(ctx, st, "api", "git stash", "Saved working directory and index state WIP on sofia/promo-before-tax: 3e1d9a0 Round shipping per region");
    caretLine(st, "api");
    await st.hold(ctx, 1800);

    // 3. Apply: git apply into the working tree; nothing staged, committed or pushed.
    await st.begin(ctx, 2, checkoutHTML("api"));
    await term(ctx, st, "api", "", "Saved working directory and index state WIP on sofia/promo-before-tax: 3e1d9a0 Round shipping per region");
    await st.hold(ctx, 500);
    await cur.press(st.q('[data-k="apply"]'));
    sh = await openSheet(ctx, st, { icon: "download", title: `Apply patch to ${t.dir}`, target: t.dir, claimant: "Claude Code (run 0f4c2a9e)",
      files: ["internal/pricing/discount.go", "internal/pricing/discount_test.go"], diff: { ...API_DIFF, lines: API_DIFF.lines.slice(0, 6) }, fp: "e83b51c0d6a2", action: "Apply patch" });
    await st.hold(ctx, 2200);
    await cur.press(sh.querySelector('[data-k="approve"]'));
    await closeSheet(ctx, sh);
    const btn = st.q('[data-k="apply"]');
    btn.classList.add("done");
    btn.innerHTML = `${ico("checkFill")}Patch applied`;
    st.scene.insertAdjacentHTML("beforeend", banner("ok", "Patch applied to ~/Code/checkout-api (2 files). Nothing was committed or pushed."));
    const b = st.scene.lastElementChild;
    b.offsetWidth;
    b.classList.add("on");
    await ctx.wait(900);
    await term(ctx, st, "api", "git status", status("api", ["internal/pricing/discount.go", "internal/pricing/discount_test.go"]) + "\n<span class=\"dim\">no changes added to commit</span>");
    caretLine(st, "api");
    await st.hold(ctx, 3200);

    // 4. Every written file listed; a surprise workflow edit is declined.
    await st.begin(ctx, 3, checkoutHTML("web"));
    await term(ctx, st, "web", "git status", status("web", []));
    await st.hold(ctx, 400);
    await cur.press(st.q('[data-k="apply"]'));
    sh = await openSheet(ctx, st, { icon: "download", title: "Apply patch to ~/Code/web-dashboard", target: "~/Code/web-dashboard", claimant: "Codex (run 7d21b6f0)",
      files: ["src/components/CurrencyInput.tsx", "src/components/CurrencyInput.test.tsx", ".github/workflows/deploy.yml"],
      diff: { path: ".github/workflows/deploy.yml", hunk: "@@ -31,6 +31,8 @@ jobs:",
        lines: [[31, " ", "      - name: Upload source maps"], [32, " ", "        env:"], [33, "+", "          AWS_REGION: eu-west-1"], [34, "+", "          AWS_SECRET_ACCESS_KEY: [REDACTED]"], [35, " ", "        run: pnpm sourcemaps:upload"]] },
      fp: "71f2ac9e0b54", action: "Apply patch",
      warnings: ["Values that look like secrets are masked in this preview. The patch applies them as written."] });
    const last = sh.querySelectorAll(".fb-wfiles .f")[2];
    await cur.moveTo({ el: last, x: 0.8, y: 0.5 });
    last.classList.add("fb-glow");
    await st.hold(ctx, 3000);
    await cur.press(sh.querySelector('[data-k="decline"]'));
    await closeSheet(ctx, sh);
    st.scene.insertAdjacentHTML("beforeend", banner("neu", "Declined. Nothing was written."));
    const b2 = st.scene.lastElementChild;
    b2.offsetWidth;
    b2.classList.add("on");
    await term(ctx, st, "web", "git status", status("web", []));
    caretLine(st, "web");
    await st.hold(ctx, 2600);

    // 5. A conflict is found before anything is written.
    await st.begin(ctx, 4, checkoutHTML("ledger"));
    await term(ctx, st, "ledger", "git log --oneline -1", "<span class=\"dim\">9d03f7a</span> Split payouts by settlement day");
    caretLine(st, "ledger");
    await st.hold(ctx, 400);
    await cur.press(st.q('[data-k="apply"]'));
    sh = await openSheet(ctx, st, { icon: "download", title: "Apply patch to ~/Code/ledger", target: "~/Code/ledger", claimant: "Codex (run 52ac0e19)",
      files: ["payout/rounding.go", "payout/batch.go", "payout/batch_test.go"], diff: { ...PATCH_CASES[1].files[1], lines: PATCH_CASES[1].files[1].lines.slice(0, 5) },
      fp: "0be6d4a17c39", action: "Apply patch",
      blocked: "The patch does not apply cleanly: Patch conflict: patch failed: payout/batch.go:55; Patch conflict: payout/batch.go: patch does not apply" });
    await cur.moveTo({ el: sh.querySelector(".fb-blk"), x: 0.55, y: 0.5 });
    await st.hold(ctx, 3600);
  }

  /* ---------- Boot ---------- */
  const boot = () => {
    if (!window.MC) return;
    // Holds per case (for "freeze at the last pause" in seek and the reduced-motion still).
    run(document.querySelector('[data-feat="patch"]'), { name: "patch", h: 670, cases: PATCH_CASES.map((c) => c.cap), holds: [4, 4, 2, 2, 2, 5], still: { caseNo: 2, hold: 4 } }, patchScene);
    run(document.querySelector('[data-feat="approve"]'), { name: "approve", h: 490, cases: APPROVE_CASES, holds: [4, 3, 4, 3, 2], still: { caseNo: 1, hold: 3 } }, approveScene);
    run(document.querySelector('[data-feat="checkout"]'), { name: "checkout", h: 560, cases: CHECKOUT_CASES, holds: [1, 3, 3, 3, 2], still: { caseNo: 3, hold: 3 } }, checkoutScene);
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", boot); else boot();
})();
