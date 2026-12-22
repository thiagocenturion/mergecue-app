/* Owned by the day section agent. "The rest of the day, handled.": a scroll-driven, fully reversible sequence.

   Desktop with motion (.is-scroll): the section is tall and its stage is pinned. Progress p (0..1 through the pinned
   range) drives everything, so scrolling back up plays it backwards:
     1. the eight core cards arrive one by one, each with its own entrance, then run a small loop of the real thing;
     2. the camera zooms out twice while two rings of more cards (real capabilities only) arrive around them;
     3. the grid blurs behind a veil and one sentence with the page's two CTAs takes the centre.
   Phones (<= 760 px) and reduced motion (.is-flow): a plain grid; cards fade in as they enter (phones) and loops run
   while visible; under reduced motion every card shows a complete still frame. Without JS: the core cards' text.
   Transforms, opacity and filter only; styles are written only when they change. Debug: ?day=<p> jumps to p; ?dayrm shows the reduced-motion version. */
(function () {
  "use strict";
  const sec = document.querySelector("section.day");
  if (!sec) return;
  // ?dayrm previews the reduced-motion version.
  const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches || /[?&]dayrm\b/.test(location.search);
  const wide = matchMedia("(min-width: 761px)");

  /* ---------- Glyphs (SF Symbol look-alikes, 24 x 24) ---------- */
  const S = (b, w) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w || 1.75}" stroke-linecap="round" stroke-linejoin="round">${b}</svg>`;
  function star(cx, cy, r) {
    const k = r * 0.2;
    return `M${cx} ${cy - r}C${cx + k} ${cy - k} ${cx + k} ${cy - k} ${cx + r} ${cy}C${cx + k} ${cy + k} ${cx + k} ${cy + k} ${cx} ${cy + r}` +
      `C${cx - k} ${cy + k} ${cx - k} ${cy + k} ${cx - r} ${cy}C${cx - k} ${cy - k} ${cx - k} ${cy - k} ${cx} ${cy - r}Z`;
  }
  const bellPath = '<path d="M12 3.6c-3.2 0-5.3 2.5-5.3 5.6v3.7c0 .9-.4 1.7-1 2.3l-.9 1c-.5.6-.1 1.4.6 1.4h13.2c.7 0 1.1-.8.6-1.4l-.9-1c-.6-.6-1-1.4-1-2.3V9.2c0-3.1-2.1-5.6-5.3-5.6z"/><path d="M9.6 17.8a2.4 2.4 0 0 0 4.8 0"/>';
  const I = {
    search: S('<circle cx="10.4" cy="10.4" r="6.4"/><path d="m15.1 15.1 5 5" stroke-width="2.2"/>'),
    sync: S('<path d="M5.4 12.2a6.8 6.8 0 0 1 12.2-4.1"/><path d="M18.6 11.8a6.8 6.8 0 0 1-12.2 4.1"/><path d="m15.6 9.6 4.1.1-.2-4.1zM8.4 14.4l-4.1-.1.2 4.1z" fill="currentColor" stroke-width="1"/>'),
    bell: S(bellPath, 1.6),
    bellSlash: S(bellPath + '<path d="M3.8 3.8l16.4 16.4" stroke-width="1.9"/>', 1.6),
    moon: S('<path d="M19.6 14.8A8.2 8.2 0 0 1 9.2 4.4a8.2 8.2 0 1 0 10.4 10.4z" fill="currentColor"/>', 1.2),
    sparkles: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="${star(13.8, 14.2, 7.4) + star(6.2, 7.2, 3.6) + star(13.4, 3.6, 2.3)}"/></svg>`,
    branch: S('<circle cx="6.6" cy="5.6" r="2.1"/><circle cx="6.6" cy="18.4" r="2.1"/><circle cx="17.4" cy="7.6" r="2.1"/><path d="M6.6 7.7v8.6M17.4 9.7c0 4-4.6 3.4-9.4 6.9"/>', 1.6),
    archive: S('<rect x="3.4" y="4.4" width="17.2" height="4.4" rx="1.2"/><path d="M5 8.8v9.2a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8.8M10 12.6h4"/>', 1.6),
    key: S('<circle cx="7.8" cy="12" r="4.2"/><path d="M12 12h9M17.4 12v3.2M20.4 12v2.4"/>', 1.7),
    lock: S('<rect x="5" y="10.6" width="14" height="10" rx="2.4"/><path d="M8.2 10.6V7.8a3.8 3.8 0 0 1 7.6 0v2.8"/>', 1.7),
    out: S('<path d="M8 16 16.4 7.6M9.6 7.4h7v7"/>', 2),
    check: S('<path d="m5.2 12.6 4.4 4.5 9.2-10.4"/>', 2.4),
    checkCircle: S('<circle cx="12" cy="12" r="8.8"/><path d="m8.2 12.4 2.7 2.8 5-5.9"/>', 1.7),
    textSize: S('<path d="M3.4 18.6 8 7.2l4.6 11.4M5.2 14.6h5.6M14 18.6l3.4-8.2 3.4 8.2M15.3 15.6h4.2"/>', 1.6),
    cal: S('<rect x="3.8" y="5.2" width="16.4" height="15" rx="2.8"/><path d="M3.8 9.8h16.4M8.4 3.4v3.4M15.6 3.4v3.4"/>', 1.6),
    pause: S('<path d="M9 6.4v11.2M15 6.4v11.2"/>', 2.4),
    eye: S('<path d="M2.6 12S6 5.8 12 5.8 21.4 12 21.4 12 18 18.2 12 18.2 2.6 12 2.6 12z"/><circle cx="12" cy="12" r="3"/>', 1.6),
    bubbles: S('<path d="M4.6 3.8h8.6a2.6 2.6 0 0 1 2.6 2.6v4.6a2.6 2.6 0 0 1-2.6 2.6H8.6l-2.9 2.4v-2.4H4.6A2.6 2.6 0 0 1 2 11V6.4a2.6 2.6 0 0 1 2.6-2.6z"/><path d="M15.8 8.2h3.6A2.6 2.6 0 0 1 22 10.8v4.6a2.6 2.6 0 0 1-2.6 2.6h-1v2.4l-2.9-2.4h-4.2A2.6 2.6 0 0 1 8.8 15.4v-1.8"/>', 1.6),
    tabs: S('<rect x="3.4" y="7" width="17.2" height="12.6" rx="2.4"/><path d="M3.6 10.8h16.8M8.4 7V4.6h7.2V7"/>', 1.6),
    shield: S('<path d="M12 3.6 5.4 6v5.2c0 4.2 2.8 7.6 6.6 9.2 3.8-1.6 6.6-5 6.6-9.2V6z"/><path d="m9 12 2.2 2.2L15.4 10"/>', 1.6),
    person: S('<circle cx="12" cy="8.4" r="3.8"/><path d="M4.6 20c.8-3.8 3.8-5.8 7.4-5.8s6.6 2 7.4 5.8"/>', 1.6),
    columns: S('<rect x="3.4" y="4.4" width="17.2" height="15.2" rx="2.4"/><path d="M9.2 4.6v14.8M14.8 4.6v14.8"/>', 1.6),
    layers: S('<path d="m12 3.8 8.6 4.6L12 13 3.4 8.4z"/><path d="m3.4 12.2 8.6 4.6 8.6-4.6M3.4 16 12 20.6 20.6 16"/>', 1.6),
    merge: S('<circle cx="6.4" cy="5.4" r="2"/><circle cx="6.4" cy="18.6" r="2"/><circle cx="17.6" cy="12" r="2"/><path d="M6.4 7.4v9.2M6.4 7.6c0 3 2.6 4.4 9.2 4.4"/>', 1.6),
    conflict: S('<path d="M10.2 3.9c.8-1.4 2.8-1.4 3.6 0l7.6 13.3c.8 1.4-.2 3.1-1.8 3.1H4.4c-1.6 0-2.6-1.7-1.8-3.1z"/><path d="M12 9v4.6"/><circle cx="12" cy="16.6" r=".6" fill="currentColor"/>', 1.6),
    paste: S('<rect x="5.4" y="4.6" width="13.2" height="16" rx="2.4"/><path d="M9.2 4.6V3.4h5.6v1.2M9 10.6h6M9 14h6M9 17.4h3.4"/>', 1.6),
    hash: S('<path d="M9.4 4.4 7.8 19.6M16.2 4.4l-1.6 15.2M4.8 9h14.8M4.2 15h14.8"/>', 1.6),
    folder: S('<path d="M3.6 7.2a2 2 0 0 1 2-2h4l2 2.2h6.8a2 2 0 0 1 2 2v8.4a2 2 0 0 1-2 2H5.6a2 2 0 0 1-2-2z"/>', 1.6),
    fence: S('<rect x="3.6" y="5" width="16.8" height="14" rx="2.4"/><path d="M7.4 9.4h9.2M7.4 12.4h9.2M7.4 15.4h5.4" stroke-dasharray="1.6 2.2"/>', 1.6),
    dial: S('<circle cx="12" cy="12" r="8.8"/><path d="M12 12 8.4 8.6"/><path d="M12 3.6v2M20.4 12h-2M5.6 12h-2"/>', 1.6),
    clock: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4h4"/>', 1.8),
    contrast: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 3.4a8.6 8.6 0 0 1 0 17.2z" fill="currentColor"/>', 1.6),
    tray: S('<path d="M3.6 13.2 6.1 6.3a2 2 0 0 1 1.9-1.4h8a2 2 0 0 1 1.9 1.4l2.5 6.9v4.6a2.6 2.6 0 0 1-2.6 2.6H6.2a2.6 2.6 0 0 1-2.6-2.6z"/><path d="M3.8 13.1h4.6c.6 0 .9.4 1.1.9.4 1 1.3 1.6 2.5 1.6s2.1-.6 2.5-1.6c.2-.5.5-.9 1.1-.9h4.6"/>', 1.6),
    sun: S('<path d="M3.2 18.2h17.6M7.2 18a4.8 4.8 0 0 1 9.6 0"/><path d="M12 6.2v2.6M5.4 9.4l1.7 1.7M18.6 9.4l-1.7 1.7M3.4 14.4h2M18.6 14.4h2"/>', 1.6),
    keyboard: S('<rect x="2.6" y="6" width="18.8" height="12" rx="2.4"/><path d="M6.4 9.6h.01M9.8 9.6h.01M13.2 9.6h.01M16.6 9.6h.01M7.6 14.4h8.8" stroke-width="2"/>', 1.6),
  };
  const PV = { gh: "demo/img/github.png", gl: "demo/img/gitlab.png", bb: "demo/img/bitbucket.png" };
  const pv = (k) => `<img class="d-pv" src="${PV[k]}" alt="" width="18" height="18" decoding="async">`;
  const AV = { "Tomás": "demo/img/tomas.png", "Sofia": "demo/img/sofia.png" };
  const av = (name, hue) => AV[name]
    ? `<img class="d-av" src="${AV[name]}" alt="" width="20" height="20" decoding="async">`
    : `<span class="d-av d-avi" style="--h:${hue}">${name[0]}</span>`;
  const pill = (tone, text, icon) => `<span class="d-pill t-${tone}">${icon ? `<i class="d-dot"></i>` : ""}${text}</span>`;
  const h = (html) => { const t = document.createElement("template"); t.innerHTML = html.trim(); return t.content.firstElementChild; };

  /* ---------- Loop helpers ---------- */
  const STOP = new Error("day-stop");
  const nt = (v, fn) => { v.classList.add("nt"); fn(); void v.offsetWidth; v.classList.remove("nt"); };
  async function type(el, text, wait, cps) {
    el.textContent = "";
    for (const c of text) { el.textContent += c; await wait(1000 / (cps || 14) * (0.6 + Math.random() * 0.8)); }
  }
  const setOn = (v, sel, on) => v.querySelectorAll(sel).forEach((e) => e.classList.toggle("on", !!on));

  /* ---------- The eight core loops ---------- */
  const VIZ = {
    // The morning digest (D116, AppModel+MorningDigest.swift): one calm notification at 9:00 with the popover's
    // counts; clicking it opens the Inbox.
    digest: {
      build: () => `<div class="vg">
        <div class="vg-top"><span class="vg-clock mono">08:59</span><span class="vg-at">${I.sun}Morning digest</span></div>
        <div class="vg-ban"><img src="assets/icon-256.png" alt="" width="26" height="26"><div><b>Your morning in MergeCue</b><em>Oldest waiting 26 h</em>
          <span class="vg-line"><i>3 need you</i> · <i>2 ready to review</i> · <i>1 ready to merge</i> · <i>1 red build</i></span></div><time>now</time></div>
        <div class="vg-inbox"><div class="vg-ih"><b>Inbox</b><span class="vg-n">3</span></div>
          <div class="vg-row">${pv("gh")}<span><b>Tomás requested changes</b> #1287</span><span class="d-btn">Fix now</span></div>
          <div class="vg-row">${pv("gl")}<span><b>CI failed</b> ledger !214</span><span class="d-btn">Investigate with AI</span></div></div>
        </div>`,
      reset(v) { nt(v, () => { v.firstElementChild.className = "vg"; v.querySelector(".vg-clock").textContent = "08:59"; setOn(v, ".vg-line i", false); }); },
      still(v) { v.firstElementChild.classList.add("ban"); v.querySelector(".vg-clock").textContent = "09:00"; },
      async run(v, wait) {
        const box = v.firstElementChild, clock = v.querySelector(".vg-clock"), parts = v.querySelectorAll(".vg-line i");
        await wait(1100);
        clock.textContent = "09:00";
        box.classList.add("tick");
        await wait(500);
        box.classList.add("ban");
        await wait(1300);
        // Read it part by part, as a person would.
        for (const p of parts) { p.classList.add("on"); await wait(650); p.classList.remove("on"); }
        await wait(900);
        box.classList.add("press");
        await wait(200);
        box.classList.remove("press");
        box.classList.add("open");
        await wait(3600);
      },
    },

    providers: {
      build: () => `<div class="vp">
        <div class="vp-row" style="--i:0">${pv("gh")}<div class="vp-tx"><span class="vp-ref">GitHub · ledger <b>#214</b></span><span class="vp-t">Retry webhooks</span></div>${pill("acc", "Review requested")}</div>
        <div class="vp-row" style="--i:1">${pv("gl")}<div class="vp-tx"><span class="vp-ref">GitLab · ledger <b>!214</b></span><span class="vp-t">Batch payouts</span></div>${pill("crit", "CI failed")}</div>
        <div class="vp-row" style="--i:2">${pv("bb")}<div class="vp-tx"><span class="vp-ref">Bitbucket · ledger <b>#214</b></span><span class="vp-t">Nightly exports</span></div>${pill("needs", "Changes requested")}</div>
        <span class="vp-tag mono">#214</span></div>`,
      reset: (v) => nt(v, () => v.firstElementChild.classList.remove("split")),
      still: (v) => v.firstElementChild.classList.add("split"),
      async run(v, wait) {
        await wait(1100);
        v.firstElementChild.classList.add("split");
        await wait(4200);
        v.firstElementChild.classList.remove("split");
        await wait(1300);
      },
    },

    keys: {
      build: () => `<div class="vk">
        <div class="vk-keys"><kbd class="vk-mod">⌘</kbd><kbd class="vk-key">K</kbd></div>
        <div class="vk-out">
          <div class="vk-search">${I.search}<span class="vk-q"></span><span class="vk-hit">harborline/ledger !214</span></div>
          <div class="vk-scr"><span class="vk-n mono">⌘1</span><span class="vk-win"><span class="vk-list"><b>Inbox</b><b>Reviews</b><b>Pull requests</b><b>Tasks</b><b>Rules</b><b>Settings</b></span></span></div>
          <div class="vk-sync">${I.sync}<span>Syncing 3 accounts</span></div>
        </div></div>`,
      reset(v) {
        nt(v, () => {
          v.querySelector(".vk").className = "vk";
          v.querySelector(".vk-q").textContent = "";
          v.querySelector(".vk-key").textContent = "K";
          v.querySelector(".vk-list").style.transform = "";
          v.querySelector(".vk-n").textContent = "⌘1";
        });
      },
      still(v) { v.querySelector(".vk").classList.add("m-search", "hit"); v.querySelector(".vk-q").textContent = "ledger"; },
      async run(v, wait) {
        const box = v.querySelector(".vk"), key = v.querySelector(".vk-key"), list = v.querySelector(".vk-list"), n = v.querySelector(".vk-n");
        const press = async (label) => { key.textContent = label; box.classList.add("down"); await wait(170); box.classList.remove("down"); };
        await wait(500);
        await press("K");
        box.classList.add("m-search");
        await wait(500);
        await type(v.querySelector(".vk-q"), "ledger", wait);
        box.classList.add("hit");
        await wait(1900);
        box.classList.remove("m-search", "hit");
        box.classList.add("m-scr");
        for (let i = 0; i < 6; i++) {
          await press(String(i + 1));
          n.textContent = "⌘" + (i + 1);
          list.style.transform = `translateY(${-i * 22}px)`;
          await wait(i === 5 ? 1300 : 820);
        }
        box.classList.remove("m-scr");
        await wait(250);
        await press("R");
        box.classList.add("m-sync");
        await wait(2400);
        box.classList.remove("m-sync");
        await wait(600);
      },
    },

    quiet: {
      build: () => `<div class="vq">
        <div class="vq-top"><span class="vq-clock mono">18:58</span><span class="vq-qh">${I.moon}Quiet hours until 07:00</span></div>
        <div class="vq-banner"><i class="vq-ni bad"><svg viewBox="0 0 24 24"><path d="M7.5 7.5l9 9M16.5 7.5l-9 9"/></svg><img src="assets/icon-256.png" alt="" width="14" height="14"></i><div><b>CI failed</b><span>test:unit · ledger</span></div><time>now</time></div>
        <div class="vq-ghost"><i class="vq-ni">${av("Tomás")}<img src="assets/icon-256.png" alt="" width="14" height="14"></i><div><b>New reply</b><span>Tomás Herrera · checkout-api</span></div></div>
        <div class="vq-held">${I.bellSlash}<span><b class="vq-n">0</b> silenced. Still in your Inbox.</span></div>
        </div>`,
      reset(v) { nt(v, () => { v.firstElementChild.className = "vq"; v.querySelector(".vq-clock").textContent = "18:58"; v.querySelector(".vq-n").textContent = "0"; }); },
      still(v) { v.firstElementChild.classList.add("night", "held"); v.querySelector(".vq-clock").textContent = "19:00"; v.querySelector(".vq-n").textContent = "3"; },
      async run(v, wait) {
        const box = v.firstElementChild, clock = v.querySelector(".vq-clock"), n = v.querySelector(".vq-n");
        await wait(600);
        box.classList.add("ban");
        await wait(2600);
        box.classList.remove("ban");
        await wait(500);
        clock.textContent = "18:59";
        await wait(700);
        clock.textContent = "19:00";
        box.classList.add("night");
        await wait(1200);
        box.classList.add("held");
        for (let i = 1; i <= 3; i++) {
          box.classList.add("drop");
          await wait(700);
          n.textContent = String(i);
          nt(v, () => box.classList.remove("drop"));
          await wait(600);
        }
        await wait(2000);
      },
    },

    rate: {
      build() {
        const nums = ["#1287", "!214", "#88", "#1290", "#301", "!57", "#302", "#77", "#1291", "!61", "#303", "#90"];
        return `<div class="vr">
          <div class="vr-head"><span class="vr-sync">${I.sync}</span><span class="vr-l">Every 15 min</span><span class="vr-c"><b class="vr-n">0</b> read now</span></div>
          <div class="vr-grid">${nums.map((x, i) => `<span class="vr-pr mono" style="--i:${i}">${x}</span>`).join("")}</div>
          <div class="vr-foot"><span class="vr-sk">Which ones are busy?</span><span class="vr-ok"><b class="vr-u">10</b> quiet ones wait their turn.</span></div>
          </div>`;
      },
      reset(v) { nt(v, () => { v.firstElementChild.className = "vr"; setOn(v, ".vr-pr", false); v.querySelector(".vr-n").textContent = "0"; v.querySelectorAll(".vr-pr").forEach((e) => e.classList.remove("hot")); }); },
      still(v) { const prs = v.querySelectorAll(".vr-pr"); prs[0].classList.add("hot"); prs[6].classList.add("hot"); v.firstElementChild.classList.add("done"); v.querySelector(".vr-n").textContent = "2"; },
      async run(v, wait) {
        const box = v.firstElementChild, prs = v.querySelectorAll(".vr-pr"), n = v.querySelector(".vr-n"), u = v.querySelector(".vr-u");
        const cycle = async (hot) => {
          box.classList.add("scan");
          await wait(1100);
          box.classList.remove("scan");
          box.classList.add("done");
          u.textContent = String(12 - hot.length);
          for (const i of hot) { prs[i].classList.add("hot"); n.textContent = String(Number(n.textContent) + 1); await wait(380); }
          await wait(2300);
          prs.forEach((e) => e.classList.remove("hot"));
          box.classList.remove("done");
        };
        await wait(500);
        await cycle([0, 6]);
        n.textContent = "0";
        await wait(500);
        await cycle([9]);
        n.textContent = "0";
        await wait(300);
      },
    },

    rules: {
      build: () => `<div class="vu">
        <p class="vu-rule"><span class="w">On</span> <span class="c t-crit">a CI failure</span> <span class="w">in</span> <span class="c">harborline/ledger</span> <span class="w">→ create an</span> <span class="c t-acc">“Investigate CI failure”</span> <span class="w">task</span></p>
        <div class="vu-prop"><div class="vu-ph">${I.sparkles}<b>Proposed by an agent</b><span class="d-pill t-mint vu-act">Active</span></div>
          <p>On a review comment in <span class="mono">web-dashboard</span> → create a “Fix review feedback” task</p>
          <div class="vu-btns"><span class="d-btn g">Activate Rule</span><span class="d-btn">Reject</span></div></div>
        </div>`,
      reset(v) { nt(v, () => { v.firstElementChild.className = "vu"; setOn(v, ".vu-rule > span", false); }); },
      still(v) { setOn(v, ".vu-rule > span", true); },
      async run(v, wait) {
        const box = v.firstElementChild, toks = v.querySelectorAll(".vu-rule > span"), act = v.querySelector(".d-btn.g");
        await wait(400);
        for (const t of toks) { t.classList.add("on"); await wait(t.classList.contains("c") ? 520 : 260); }
        await wait(2400);
        box.classList.add("prop");
        await wait(2600);
        act.classList.add("press");
        await wait(180);
        act.classList.remove("press");
        box.classList.add("active");
        await wait(2600);
      },
    },

    thread: {
      build: () => `<div class="vt">
        <pre class="vt-raw mono">\`Promo.Apply\` runs on the taxed amount,
so VAT is charged on the full price :thinking:

| €10 promo on €100 | Charged | Expected |
| --- | --- | --- |
| 20% VAT | €110.00 | €108.00 |</pre>
        <div class="vt-ren">
          <div class="vt-code mono"><div><i>138</i>total := cart.Subtotal()</div><div class="hl"><i>139</i>total = promo.Apply(total.WithTax())</div></div>
          <div class="vt-hd">${av("Tomás")}<b>Tomás</b><span>requested changes · discount.go:139</span></div>
          <p><code>Promo.Apply</code> runs on the taxed amount, so VAT is charged on the full price. 🤔 <a>@sofia</a></p>
          <table><tr><th>€10 promo on €100</th><th>Charged</th><th>Expected</th></tr><tr><td>20% VAT</td><td>€110.00</td><td>€108.00</td></tr></table>
        </div></div>`,
      reset: (v) => nt(v, () => { v.firstElementChild.className = "vt"; }),
      still: (v) => v.firstElementChild.classList.add("ren"),
      async run(v, wait) {
        const box = v.firstElementChild;
        await wait(1900);
        box.classList.add("ren");
        await wait(5200);
        box.classList.remove("ren");
        await wait(900);
      },
    },

    demo: {
      build: () => `<div class="vd">
        <div class="vd-bar"><span>Demo mode</span><span class="vd-sw"><i></i></span><span class="d-pill t-wait vd-badge">Demo data</span></div>
        <div class="vd-list">
          <div style="--i:0">${pv("gh")}<b>checkout-api #1287</b><span>Apply promo codes before tax</span></div>
          <div style="--i:1">${pv("gl")}<b>ledger !214</b><span>Batch multi-currency payouts</span></div>
          <div style="--i:2">${pv("bb")}<b>web-dashboard #88</b><span>Dark mode for invoices</span></div>
        </div>
        <p class="vd-empty">No accounts connected yet.</p></div>`,
      reset: (v) => nt(v, () => { v.firstElementChild.className = "vd"; }),
      still: (v) => v.firstElementChild.classList.add("on"),
      async run(v, wait) {
        const box = v.firstElementChild;
        await wait(1300);
        box.classList.add("on");
        await wait(4600);
        box.classList.remove("on");
        await wait(1200);
      },
    },
  };

  /* ---------- More cards: real capabilities (DECISIONS.md, FEATURES.md, the app's own labels) ---------- */
  const RING1 = [
    { t: "Stacked pull requests", d: "The whole stack on one board, base to tip.", v: `<div class="r-stack">${["#301 Payout schema", "#302 Payout API", "#303 Payout screen"].map((x, i) => `<span style="--i:${i}">${I.branch}${x}</span>`).join("")}</div>` },
    { t: "Snooze until it matters", d: "S hides an item until you want it back.", v: `<div class="r-menu"><span>In 1 hour</span><span class="sel">Tomorrow 9:00</span><span>Monday 9:00</span></div>` },
    { t: "Triage without the mouse", d: "E done, S snooze, U unread, F fix, J and K to move.", v: `<div class="r-keys">${["E", "S", "U", "F", "O", "J", "K"].map((k) => `<kbd>${k}</kbd>`).join("")}</div>` },
    { t: "Know when it merged", d: "It stays on the board, and you hear about it.", v: `<div class="r-note"><img src="assets/icon-256.png" alt="" width="24" height="24"><div><b>Merged · harborline/checkout-api #1290</b><span>Pull request · Round VAT per line</span></div></div>` },
    { t: "Archive in one click", d: "Done with it? Archive. ⌘Z brings it back.", v: `<div class="r-banner">${I.archive}<span>Archived web-dashboard #77</span><b>Undo</b></div>` },
    { t: "Approvals stand out", d: "Who approved, at a glance, on every card.", v: `<div class="r-appr"><span class="r-avs">${av("P", 280)}${av("M", 150)}</span>${pill("mint", "Approved by Priya and Mei", true)}</div>` },
    { t: "Fits your AI policy", d: "MCP and prompts, Prompts only, or No AI at all.", v: `<div class="r-seg"><span class="sel">MCP and prompts</span><span>Prompts only</span><span>No AI</span></div>` },
    { t: "Tokens stay in the Keychain", d: "Never in the database, the logs or your agent's reach.", v: `<div class="r-kc">${I.lock}<span><b>Keychain</b>3 tokens, this Mac only</span></div>` },
    { t: "No telemetry", d: "No analytics, no account, no server of ours.", v: `<div class="r-zero"><b>0</b><span>events sent<br>about you</span></div>` },
    { t: "Read-only tokens welcome", d: "Can't write? The action opens the provider page.", v: `<div class="r-row"><span class="d-btn">Open on GitHub ${I.out}</span></div>` },
    { t: "SSO orgs in one click", d: "Authorize your token for the organization.", v: `<div class="r-row"><span class="d-btn g">Authorize for harborline</span></div>` },
    { t: "Your text size", d: "Sizes text in the window and the popover.", v: `<div class="r-size"><span class="a1">Aa</span><span class="r-track"><i></i></span><span class="a2">Aa</span></div>` },
    { t: "VoiceOver ready", d: "Rows carry the same commands as the keys.", v: `<div class="r-vo">Tomás requested changes, checkout-api #1287. <b>Actions available.</b></div>` },
    { t: "Only the repos you watch", d: "A 500-repository workspace, two of them synced.", v: `<div class="r-watch"><span class="on">${I.check}harborline/ledger</span><span class="on">${I.check}harborline/checkout-api</span><span><i></i>harborline/legacy-billing</span></div>` },
    { t: "Off on your days off", d: "Holidays in your calendar pause sync for the day.", v: `<div class="r-cal"><span class="r-day"><small>Fri</small><b>25</b></span><span><b>Christmas Day</b>Automatic sync paused</span></div>` },
    { t: "Pause alerts", d: "For an hour, or until tomorrow morning.", v: `<div class="r-row"><span class="d-btn">Pause for 1 Hour</span><span class="d-btn">Until Tomorrow</span></div>` },
  ];
  const RING2 = [
    ["reviews", "Review lanes", "To review, changes, approved"], ["bubbles", "One card per conversation", "Replies grouped, never scattered"],
    ["tabs", "Pull requests in tabs", "⌘W closes one"], ["keyboard", "⌃⌥⌘M from anywhere", "The menu bar, one chord away"],
    ["conflict", "Merge conflicts flagged", "Before CI tells you"], ["checkCircle", "Re-approval needed", "Caught when an approval resets"],
    ["eye", "Updated since your review", "New commits, surfaced"], ["contrast", "Graphite or Midnight blue", "Two dark modes"],
    ["person", "Avatars everywhere", "Every author and reviewer"], ["tray", "A Mine filter", "Just your own pull requests"],
    ["paste", "Paste the agent's answer", "It becomes a reply you approve"], ["hash", "A handoff code per task", "Only your agent can claim it"],
    ["folder", "The agent's own worktree", "With MCP, yours stays as it is"], ["fence", "Untrusted text, fenced", "A log line stays a log line"],
    ["bell", "One needs-you number", "Menu bar, sidebar and Inbox agree"], ["sparkles", "Code suggestions rendered", "As the reviewer wrote them"],
    ["layers", "Groups and stacks on boards", "Grid or list, per block"], ["columns", "Resizable columns", "The split line goes where you drag it"],
    ["merge", "Ready to merge, surfaced", "On GitHub and GitLab"], ["clock", "Working hours for sync", "Quiet outside them"],
  ];
  I.reviews = I.checkCircle;

  /* ---------- Build ---------- */
  const world = sec.querySelector(".day-world");
  const pin = sec.querySelector(".day-pin");
  const head = sec.querySelector(".day-head");
  const veil = sec.querySelector(".day-veil");
  const fade = sec.querySelector(".day-fade");
  const finale = sec.querySelector(".day-finale");
  const core = Array.from(sec.querySelectorAll(".day-core .dcard"));
  core.forEach((card) => {
    const viz = VIZ[card.dataset.viz];
    const v = card.querySelector(".dv");
    v.innerHTML = viz.build();
    card._viz = viz;
    card._v = v;
    viz.reset(v);
  });
  const ring1 = RING1.map((r) => h(`<article class="dcard dr1"><h3>${r.t}</h3><p>${r.d}</p><div class="dr-v" aria-hidden="true">${r.v}</div></article>`));
  const ring2 = RING2.map(([icon, t, d]) => h(`<article class="dcard dr2"><span class="dr2-i" aria-hidden="true">${I[icon]}</span><h3>${t}</h3><p>${d}</p></article>`));
  sec.querySelector(".day-ring1").append(...ring1);
  sec.querySelector(".day-ring2").append(...ring2);

  /* ---------- Loop runner ---------- */
  function runner(card) {
    let tok = null;
    return {
      start() {
        if (tok) return;
        const t = { dead: false, ids: new Set() };
        tok = t;
        const wait = (ms) => new Promise((res, rej) => {
          if (t.dead) return rej(STOP);
          const id = setTimeout(() => { t.ids.delete(id); t.dead ? rej(STOP) : res(); }, ms);
          t.ids.add(id);
        });
        (async () => {
          try {
            for (;;) { card._viz.reset(card._v); await wait(80); await card._viz.run(card._v, wait); }
          } catch (e) { if (e !== STOP) console.error(e); }
        })();
      },
      stop(reset) {
        if (!tok) return;
        tok.dead = true;
        tok.ids.forEach(clearTimeout);
        tok = null;
        if (reset) card._viz.reset(card._v);
      },
    };
  }
  core.forEach((c) => { c._run = runner(c); });

  /* ---------- Geometry: a 7 x 7 grid of 360 x 230 cells, the core in the middle 3 x 3 (one wide card) ---------- */
  const CW = 360, CH = 230, G = 20, W = 7 * CW + 6 * G, H = 7 * CH + 6 * G;
  const CORE_W = 3 * CW + 2 * G, CORE_H = 3 * CH + 2 * G;
  // digest, providers, keys / quiet, rate, rules / thread (wide), demo
  const corePos = [[-1, -1], [0, -1], [1, -1], [-1, 0], [0, 0], [1, 0], [-1, 1, 2], [1, 1]];
  const ringCells = (d) => {
    const cells = [];
    for (let r = -d; r <= d; r++) for (let c = -d; c <= d; c++) {
      if (Math.max(Math.abs(r), Math.abs(c)) !== d) continue;
      if (d === 3 && Math.abs(r) === 3 && Math.abs(c) === 3) continue; // corners sit in the vignette
      cells.push([c, r]);
    }
    // Clockwise from twelve o'clock, so each ring sweeps in.
    return cells.sort((a, b) => ang(a) - ang(b));
  };
  const ang = ([c, r]) => { const a = Math.atan2(c * (CW + G), -r * (CH + G)); return a < 0 ? a + Math.PI * 2 : a; };
  function place(el, c, r, span) {
    span = span || 1;
    el.style.left = (c + 3) * (CW + G) + "px";
    el.style.top = (r + 3) * (CH + G) + "px";
    el.style.width = span * CW + (span - 1) * G + "px";
    el.style.height = CH + "px";
    // Direction from the centre, for the ring entrances.
    const x = (c + (span - 1) / 2) * (CW + G), y = r * (CH + G), len = Math.hypot(x, y) || 1;
    el._dx = x / len; el._dy = y / len;
  }

  /* ---------- Timeline ---------- */
  const clamp = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
  const lin = (p, a, b) => clamp((p - a) / (b - a));
  const eo = (t) => 1 - Math.pow(1 - t, 3);
  const eio = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
  const mix = (a, b, t) => a + (b - a) * t;
  const T = { core0: 0.03, coreStep: 0.045, coreDur: 0.07, zoomA: [0.43, 0.6], ring1: [0.45, 0.58], zoomB: [0.62, 0.77], ring2: [0.63, 0.75], veil: [0.79, 0.87], claim: [0.82, 0.91] };
  // A unique arrival for each core card (transform / opacity / filter of t in 0..1).
  const ENTER = [
    (e) => `translate3d(${(1 - e) * 110}px,${(1 - e) * -26}px,0) scale(${0.92 + 0.08 * e})`,
    (e) => `translate3d(${(1 - e) * -90}px,0,0)`,
    (e) => `translate3d(0,${(1 - e) * -46}px,0) scale(${0.94 + 0.06 * e})`,
    () => "none",
    (e) => `translate3d(0,${(1 - e) * 64}px,0)`,
    (e) => `scale(${0.84 + 0.16 * e}) rotate(${(1 - e) * -4}deg)`,
    (e) => `perspective(1200px) rotateX(${(1 - e) * 24}deg)`,
    (e) => `perspective(1200px) rotateY(${(1 - e) * -30}deg)`,
  ];

  let mode = null, geo = null, lastP = -1, forced = null;
  const write = (el, prop, val) => { if (el["_" + prop] !== val) { el["_" + prop] = val; el.style[prop] = val; } };

  function measure() {
    const vw = pin.clientWidth, vh = pin.clientHeight;
    const headB = head.offsetTop + head.offsetHeight;
    const avail = vh - headB - 46;
    const s0 = Math.min((vw - 64) / CORE_W, avail / CORE_H, 1);
    const s1 = Math.min((vw - 40) / (5 * CW + 4 * G), (vh - 96) / (5 * CH + 4 * G));
    const s2 = Math.min(vw / W, (vh - 40) / H) * 1.04;
    geo = { vw, vh, s0, s1, s2, s3: s2 * 0.93, y0: headB + 22 + avail / 2, y1: (vh + 70) / 2 };
  }

  function frame() {
    if (mode !== "scroll") return;
    const r = sec.getBoundingClientRect();
    const range = sec.offsetHeight - geo.vh;
    const p = forced != null ? forced : clamp(-r.top / range);
    if (Math.abs(p - lastP) < 0.00005) return;
    lastP = p;

    // Camera.
    let s, cy;
    if (p < T.zoomA[0]) { s = geo.s0; cy = geo.y0; }
    else if (p < T.zoomA[1]) { const t = eio(lin(p, ...T.zoomA)); s = mix(geo.s0, geo.s1, t); cy = mix(geo.y0, geo.y1, t); }
    else if (p < T.zoomB[0]) { s = geo.s1; cy = geo.y1; }
    else if (p < T.zoomB[1]) { s = mix(geo.s1, geo.s2, eio(lin(p, ...T.zoomB))); cy = geo.y1; }
    else { s = mix(geo.s2, geo.s3, lin(p, T.zoomB[1], 1)); cy = geo.y1; }
    const tx = geo.vw / 2 - (s * W) / 2, ty = cy - (s * H) / 2;
    write(world, "transform", `translate3d(${tx.toFixed(2)}px,${ty.toFixed(2)}px,0) scale(${s.toFixed(4)})`);

    // Heading leaves as the camera pulls back.
    const hh = lin(p, 0.43, 0.5);
    write(head, "opacity", String(1 - hh));
    write(head, "transform", hh ? `translate3d(0,${(-hh * 28).toFixed(1)}px,0)` : "none");
    write(fade, "opacity", String(lin(p, 0.5, 0.7).toFixed(3)));

    // Phase 3: veil and sentence.
    const vv = lin(p, ...T.veil);
    write(veil, "opacity", vv.toFixed(3));
    const cl = eo(lin(p, ...T.claim));
    write(finale, "opacity", cl.toFixed(3));
    write(finale, "transform", `translate3d(-50%,calc(-50% + ${((1 - cl) * 26).toFixed(1)}px),0) scale(${(0.965 + 0.035 * cl).toFixed(4)})`);
    finale.classList.toggle("live", cl > 0.5);

    // Core cards.
    core.forEach((card, i) => {
      const a = T.core0 + i * T.coreStep;
      const t = lin(p, a, a + T.coreDur), e = eo(t);
      write(card, "opacity", t >= 1 ? "1" : Math.min(1, t * 1.7).toFixed(3));
      write(card, "transform", t >= 1 ? "none" : ENTER[i](e));
      if (card.dataset.viz === "quiet") write(card, "filter", t >= 1 ? "none" : `blur(${((1 - e) * 10).toFixed(1)}px)`);
      if (t > 0.55 && vv < 0.5) card._run.start();
      else if (t < 0.3) card._run.stop(true);
      else if (vv >= 0.5) card._run.stop(false);
    });

    // Rings: they arrive from just outside, sweeping clockwise.
    const ring = (list, [a, b], dist) => {
      const step = (b - a) / list.length;
      list.forEach((el, i) => {
        const t = lin(p, a + i * step, a + i * step + 0.05), e = eo(t);
        write(el, "opacity", t >= 1 ? "1" : t.toFixed(3));
        write(el, "transform", t >= 1 ? "none" : `translate3d(${(el._dx * dist * (1 - e)).toFixed(1)}px,${(el._dy * dist * (1 - e)).toFixed(1)}px,0) scale(${(0.9 + 0.1 * e).toFixed(3)})`);
      });
    };
    ring(ring1, T.ring1, 120);
    ring(ring2, T.ring2, 160);
  }

  function clearInline(el) {
    ["transform", "opacity", "filter", "visibility", "left", "top", "width", "height"].forEach((k) => { el.style[k] = ""; el["_" + k] = undefined; });
  }

  /* ---------- Modes ---------- */
  let io = null;
  function enterScroll() {
    mode = "scroll";
    sec.classList.remove("is-flow");
    sec.classList.add("is-scroll");
    core.forEach((c, i) => place(c, corePos[i][0], corePos[i][1], corePos[i][2]));
    ringCells(2).forEach((cell, i) => place(ring1[i], cell[0], cell[1]));
    ringCells(3).forEach((cell, i) => place(ring2[i], cell[0], cell[1]));
    world.style.width = W + "px";
    world.style.height = H + "px";
    measure();
    lastP = -1;
    frame();
  }
  function enterFlow() {
    mode = "flow";
    sec.classList.remove("is-scroll");
    sec.classList.add("is-flow");
    [world, head, fade, veil, finale, ...core, ...ring1, ...ring2].forEach(clearInline);
    world.style.width = world.style.height = "";
    core.forEach((c) => c._run.stop(false));
    if (reduced) {
      sec.classList.add("is-rm");
      sec.querySelectorAll(".dcard, .day-finale").forEach((c) => c.classList.add("in"));
      core.forEach((c) => c._viz.still(c._v));
      return;
    }
    if (io) io.disconnect();
    io = new IntersectionObserver((entries) => {
      for (const en of entries) {
        const el = en.target;
        if (en.isIntersecting) el.classList.add("in");
        if (!el._run) continue;
        if (en.intersectionRatio >= 0.35) el._run.start();
        else if (!en.isIntersecting) el._run.stop(true);
      }
    }, { threshold: [0, 0.35] });
    sec.querySelectorAll(".dcard, .day-finale").forEach((el) => io.observe(el));
  }
  function pickMode() {
    const want = wide.matches && !reduced ? "scroll" : "flow";
    if (want === mode) return;
    if (io && want === "scroll") { io.disconnect(); io = null; }
    want === "scroll" ? enterScroll() : enterFlow();
  }

  // Tabbing to the CTAs while the sentence isn't shown yet jumps to the end of the sequence.
  finale.addEventListener("focusin", () => {
    if (mode !== "scroll" || lastP >= T.claim[1]) return;
    const top = sec.getBoundingClientRect().top + scrollY;
    scrollTo({ top: top + (T.claim[1] + 0.02) * (sec.offsetHeight - geo.vh), behavior: "instant" });
  });

  let queued = false;
  const tick = () => { queued = false; frame(); };
  addEventListener("scroll", () => { if (mode === "scroll" && !queued) { queued = true; requestAnimationFrame(tick); } }, { passive: true });
  addEventListener("resize", () => { pickMode(); if (mode === "scroll") { measure(); lastP = -1; frame(); } });
  wide.addEventListener("change", pickMode);
  document.addEventListener("visibilitychange", () => { if (document.hidden) core.forEach((c) => c._run.stop(false)); else { lastP = -1; frame(); } });

  pickMode();

  // Debug seek: ?day=0.5 scrolls to that progress (and holds it, for headless screenshots, with &dayhold).
  const q = new URLSearchParams(location.search);
  if (q.has("day") && mode === "scroll") {
    const p = clamp(parseFloat(q.get("day")) || 0);
    if (q.has("dayhold")) forced = p;
    addEventListener("load", () => {
      const top = sec.getBoundingClientRect().top + scrollY;
      scrollTo({ top: top + p * (sec.offsetHeight - geo.vh), behavior: "instant" });
      lastP = -1;
      frame();
    });
  }
})();
