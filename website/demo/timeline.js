// Hero demo timeline: plays MergeCue's views like a screen recording, with a scripted cursor, clicks, typing and a
// gentle camera. Deterministic and seekable: ?t=<seconds> jumps to a frame and pauses (for checking frames);
// ?view=inbox|handoff|working|result|popover shows one replica at 1:1 for comparison with the app renders.
// Desktop only (min-width 901px); paused off-screen or in a hidden tab; a still frame under reduced motion.
(function () {
  "use strict";

  var V = window.MCDemoViews;
  var host = document.querySelector(".demo-host");
  if (!V || !host) return;

  var W = 1600, H = 900;
  var params = new URLSearchParams(location.search);
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var CMD = function (id) { return "Work on MergeCue task " + id + ". Use MergeCue MCP for context and status updates. Work only in the designated checkout. Stop before publishing anything."; };

  // ---------- Debug: one view at 1:1 ----------
  if (params.get("view")) { debugView(params.get("view")); return; }
  if (!window.matchMedia("(min-width: 901px)").matches && !params.has("t")) return;

  var screen = document.createElement("div");
  screen.className = "demo-screen";
  var cam = document.createElement("div");
  cam.className = "demo-cam";
  screen.appendChild(cam);
  host.appendChild(screen);
  host.hidden = false;
  host.closest(".desk").classList.add("has-demo");

  var S0 = 1;
  function fit() { S0 = host.clientWidth / W; screen.style.transform = "scale(" + S0 + ")"; }
  fit();
  window.addEventListener("resize", fit, { passive: true });

  // ---------- Helpers ----------
  function q(sel) { return cam.querySelector(sel); }
  var camState = { s: 1, cx: W / 2, cy: H / 2 };
  function center(sel, dx, dy) {
    var el = typeof sel === "string" ? q(sel) : sel;
    if (!el) return null;
    var r = el.getBoundingClientRect(), sr = screen.getBoundingClientRect();
    var t = camTranslate(camState);
    var x = ((r.left + r.width / 2 - sr.left) / S0 - t.x) / camState.s;
    var y = ((r.top + r.height / 2 - sr.top) / S0 - t.y) / camState.s;
    return { x: x + (dx || 0), y: y + (dy || 0) };
  }
  function camTranslate(c) {
    var tx = W / 2 - c.cx * c.s, ty = H / 2 - c.cy * c.s;
    tx = Math.min(0, Math.max(W - W * c.s, tx));
    ty = Math.min(0, Math.max(H - H * c.s, ty));
    return { x: tx, y: ty };
  }
  function ease(p) { return p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2; }
  function setHTML(sel, html) { var el = q(sel); if (el) el.innerHTML = html; return el; }
  function on(sel, yes) { var el = q(sel); if (el) el.classList.toggle("on", yes !== false); }

  // ---------- Timeline model ----------
  var events = [], moves = [], cams = [], types = [];
  function at(t, fn) { events.push({ t: t, fn: fn }); }
  function move(t, target, dur, dx, dy) { moves.push({ t: t, target: target, dur: dur || 0.8, dx: dx || 0, dy: dy || 0 }); }
  function camera(t, s, focus, dur) { cams.push({ t: t, s: s, focus: focus, dur: dur || 0.9 }); }
  function type(t0, t1, sel, text) { types.push({ t0: t0, t1: t1, sel: sel, text: text }); }
  function hover(t, sel) { at(t, function () { var el = q(sel); if (el) el.classList.add("hover"); }); }
  function click(t, sel, fn) {
    at(t, function (now) {
      var cur = q(".d-cursor"); cur.classList.add("down");
      var el = q(sel); if (el) el.classList.add("down");
      if (now - t < 0.5) ripple();
    });
    at(t + 0.16, function () {
      q(".d-cursor").classList.remove("down");
      var el = q(sel); if (el) el.classList.remove("down", "hover");
      if (fn) fn();
    });
  }
  function ripple() {
    var c = q(".d-cursor"); var r = document.createElement("span");
    r.className = "d-ripple"; r.style.left = (cursorPos.x + 3) + "px"; r.style.top = (cursorPos.y + 3) + "px";
    cam.appendChild(r); setTimeout(function () { r.remove(); }, 700);
  }
  // Cursor goes to `sel`, waits, clicks; `fn` runs on release.
  function go(tArrive, sel, fn, opts) {
    opts = opts || {};
    move(tArrive, sel, opts.dur || 0.8, opts.dx, opts.dy);
    if (!opts.noHover) hover(tArrive, sel);
    if (fn !== null) click(tArrive + (opts.wait || 0.35), sel, fn);
  }

  // ---------- Mounting ----------
  var body = function () { return q(".d-winbody"); };
  function inbox(state) { body().innerHTML = V.inboxView(state); }
  function popOpen(state) {
    var slot = q(".d-popslot");
    slot.innerHTML = V.popover(state);
    var pop = slot.firstChild, icon = q("[data-hit=mbicon]");
    var c = center(icon) || { x: 1450 };
    pop.style.left = Math.min(W - 448, Math.max(8, c.x - 300)) + "px";
    icon.classList.add("open");
    pop.offsetWidth; // flush so the drop-down transition runs
    pop.classList.add("on");
  }
  function popClose() { on(".d-pop", false); var i = q("[data-hit=mbicon]"); if (i) i.classList.remove("open"); }
  function sheet(html) { setHTML(".d-sheetslot", html); on(".d-dim"); var s = q(".d-sheetslot").firstChild; s.offsetWidth; s.classList.add("on"); }
  function sheetClose() { on(".d-dim", false); on(".d-sheet", false); }
  function toast(text) { setHTML(".d-toastslot", V.toast(text)); var t = q(".d-toast"); t.offsetWidth; t.classList.add("on"); }
  function toastOff(t) { at(t, function () { on(".d-toast", false); }); }
  function status(st) { setHTML(".d-tstatus", V.taskPill(st)); }
  function slot(html) { var s = setHTML(".d-tslot", html); if (s && s.firstChild) s.firstChild.classList.add("fadein"); }
  function phase(i, pill, text, files, acts) {
    cam.querySelectorAll("[data-ph]").forEach(function (p) { var n = +p.getAttribute("data-ph"); p.classList.toggle("on", n <= i); p.classList.toggle("cur", n === i); });
    setHTML(".d-runpill", pill); setHTML(".d-runtext", text);
    if (files) setHTML(".d-chgfiles", files);
    if (acts) setHTML(".d-actn", acts);
  }

  var D = V.D;

  // ---------- Scene 1: review comment from Tomás, end to end ----------
  var T = 0;
  at(T, function () { inbox({ list: ["ledger", "mobile"], needs: 5, prog: 1, ready: 2 }); });
  go(T + 1.9, "[data-hit=mbicon]", function () {
    popOpen({ needs: [{ g: D.promoG, i: D.promoI }, { g: D.ledgerG, i: D.ledgerI }, { g: D.mobileG, i: D.mobileI }], progress: true, inbox: 6, count: 6 });
    var g = q('[data-id="g-promo"]'), i = q('[data-id="i-promo"]'); if (g) g.classList.add("enter"); if (i) i.classList.add("enter", "hl");
  }, { dur: 0.9 });
  camera(T + 2.5, 1.35, '[data-id="i-promo"]', 0.9);
  go(T + 3.9, '[data-id="i-promo"] .tx', function () {
    popClose();
    inbox({ list: ["promo", "ledger", "mobile"], sel: "promo", detail: "promo", needs: 6 });
    var g = q('[data-id="wg-promo"]'), i = q('[data-id="wi-promo"]'); if (g) g.classList.add("enter"); if (i) i.classList.add("enter");
    q(".d-detail").classList.add("fadein");
  });
  camera(T + 4.5, 1, null, 0.8);
  camera(T + 5.5, 1.5, ".d-cm", 1);
  move(T + 6.9, ".d-cm p", 0.9, -60, 10);
  go(T + 8.6, "[data-hit=bigfix]", function () {
    body().innerHTML = V.taskView({ title: "Address Tom&aacute;s's review", status: "wait", prov: "gh", provName: "GitHub", repo: "harborline/checkout-api", num: "#1287", file: "discount.go:139", taskId: "mc_pr0m07", agent: "claude" });
  }, { dur: 1 });
  camera(T + 9.2, 1, null, 0.7);
  camera(T + 10.1, 1.4, ".d-handoff", 1);
  type(T + 10.8, T + 13.0, ".d-cmdtext", CMD("mc_pr0m07"));
  go(T + 13.9, "[data-hit=openagent]", null, { dur: 0.9 });
  click(T + 14.3, "[data-hit=openagent]");
  at(T + 15.1, function () { status("prog"); slot(V.workingCard({ agentName: "Claude Code" })); phase(0, "Investigating", "Reading the review thread and diff", null, "1"); });
  camera(T + 15.1, 1.35, ".d-tr", 0.9);
  at(T + 16.1, function () { phase(1, "Planning", "Planning the change in discount.go", null, "2"); });
  at(T + 17.1, function () { phase(2, "Editing", "Editing internal/pricing/discount.go", "internal/pricing/discount.go", "3"); });
  at(T + 18.1, function () { phase(3, "Testing", "Testing: go test ./internal/pricing/...", "internal/pricing/discount.go, internal/pricing/discount_test.go", "5"); });
  at(T + 19.1, function () { phase(4, "Finalizing", "Writing the summary and the proposed reply", null, "6"); });
  at(T + 19.9, function () { status("ready"); slot(V.readyCard({ agentName: "Claude Code", tests: 63, files: "internal/pricing/discount.go, internal/pricing/discount_test.go" })); });
  go(T + 21.0, "[data-hit=reviewpatch]", function () { body().innerHTML = V.resultView(); q(".d-rmain").classList.add("fadein"); }, { dur: 0.9 });
  camera(T + 21.6, 1, null, 0.6);
  camera(T + 22.5, 1.3, ".d-rcard", 1.1);
  camera(T + 24.0, 1.45, ".d-rbar .d-btn", 0.9);
  go(T + 24.8, "[data-hit=apply]", function () {
    var b = q("[data-hit=apply]"); b.classList.add("done"); setHTML(".d-applytx", "Patch applied");
    q(".d-pub").classList.add("on");
    toast("Patch applied to your local branch. Nothing was pushed.");
  }, { dur: 0.9 });
  toastOff(T + 26.9);
  camera(T + 25.1, 1, null, 0.6);
  camera(T + 25.9, 1.45, ".d-pub", 0.7);
  go(T + 26.8, "[data-hit=publish]", function () { sheet(V.replySheet()); }, { dur: 0.9 });
  camera(T + 27.3, 1, null, 0.5);
  camera(T + 27.9, 1.45, ".d-replysheet", 0.9);
  go(T + 29.3, "[data-hit=postreply]", function () { sheetClose(); toast("Reply posted to @tomas on harborline/checkout-api #1287."); }, { dur: 0.9 });
  toastOff(T + 33.0);
  camera(T + 30.0, 1, null, 0.9);

  // ---------- Scene 2: red CI on the ledger, investigated by Codex ----------
  T = 33.3;
  at(T, function () { inbox({ list: ["ledger", "mobile", "dash"], needs: 5, prog: 0, ready: 3 }); setHTML(".d-toastslot", ""); });
  go(T + 1.2, '[data-id="wi-ledger"] .d-ttl', function () {
    inbox({ list: ["ledger", "mobile", "dash"], sel: "ledger", detail: "ledger", needs: 5, prog: 0, ready: 3 }); q(".d-detail").classList.add("fadein");
  }, { dur: 0.9, dx: -40 });
  camera(T + 2.2, 1.4, ".d-detail .d-code", 1);
  go(T + 4.3, "[data-hit=wbtn-ledger]", function () {
    body().innerHTML = V.taskView({ title: "Investigate test:unit", status: "wait", prov: "gl", provName: "GitLab", repo: "harborline/ledger", num: "!214", file: "test:unit", taskId: "mc_l9dg31", agent: "codex", ci: true });
  }, { dur: 1 });
  camera(T + 4.8, 1, null, 0.6);
  camera(T + 5.6, 1.4, ".d-handoff", 0.9);
  type(T + 6.1, T + 7.6, ".d-cmdtext", CMD("mc_l9dg31"));
  go(T + 8.3, "[data-hit=openagent]", function () {}, { dur: 0.8 });
  at(T + 9.2, function () { status("prog"); slot(V.workingCard({ agentName: "Codex" })); phase(0, "Investigating", "Reading the CI log excerpt", null, "1"); });
  camera(T + 9.2, 1.35, ".d-tr", 0.8);
  at(T + 10.0, function () { phase(1, "Planning", "Reproducing test_jpy_payout", null, "2"); });
  at(T + 10.8, function () { phase(2, "Editing", "Editing ledger/settlement/payout.py", "ledger/settlement/payout.py", "3"); });
  at(T + 11.6, function () { phase(3, "Testing", "Testing: pytest tests/settlement -q", "ledger/settlement/payout.py, tests/settlement/test_batch.py", "4"); });
  at(T + 12.4, function () { phase(4, "Finalizing", "Writing the summary", null, "5"); });
  at(T + 13.1, function () { status("ready"); slot(V.readyCard({ agentName: "Codex", tests: 57, files: "ledger/settlement/payout.py, tests/settlement/test_batch.py" })); });
  camera(T + 14.6, 1, null, 0.9);

  // ---------- Scene 3: Fix all feedback on web-dashboard #912 ----------
  T = 49.2;
  at(T, function () { inbox({ list: ["dash", "mobile"], sel: "dash", detail: "dash", needs: 4, prog: 0, ready: 3 }); q(".d-detail").classList.add("fadein"); });
  camera(T + 0.6, 1.35, ".d-detail", 1);
  go(T + 1.9, "[data-hit=fixall]", function () {
    body().innerHTML = V.taskView({ title: "Address Ingrid's review", status: "prog", prov: "gh", provName: "GitHub", repo: "harborline/web-dashboard", num: "#912", file: "PayoutsTable.tsx:87", taskId: "mc_f1x912", agent: "claude" });
    slot(V.workingCard({ agentName: "Claude Code" })); phase(0, "Investigating", "Reading 4 review threads and the failing e2e test", null, "1");
  }, { dur: 1 });
  camera(T + 2.6, 1, null, 0.6);
  camera(T + 3.2, 1.35, ".d-tr", 0.8);
  at(T + 3.6, function () { phase(1, "Planning", "Planning one change per thread", null, "2"); });
  at(T + 4.3, function () { phase(2, "Editing", "Editing PayoutsTable.tsx, usePayouts.ts, exportCsv.ts", "src/payouts/PayoutsTable.tsx, usePayouts.ts, exportCsv.ts", "4"); });
  at(T + 5.0, function () { phase(3, "Testing", "Testing: npm run test:payouts", null, "6"); });
  at(T + 5.7, function () { status("ready"); slot(V.readyCard({ agentName: "Claude Code", tests: 27, files: "src/payouts/PayoutsTable.tsx, usePayouts.ts, exportCsv.ts, payouts.ts" })); });
  go(T + 7.0, "[data-hit=reviewpatch]", function () { sheet(V.fixallSheet()); }, { dur: 0.9 });
  camera(T + 7.4, 1, null, 0.5);
  camera(T + 8.0, 1.35, ".d-fixsheet", 0.9);
  [0, 1, 2].forEach(function (k, n) {
    go(T + 9.2 + n * 0.8, '[data-chk="' + k + '"]', function () { on('[data-chk="' + k + '"]'); setHTML(".d-chkn", String(2 + n)); }, { dur: 0.55, wait: 0.2, noHover: true });
  });
  go(T + 12.0, "[data-hit=postall]", function () { sheetClose(); toast("4 replies posted on harborline/web-dashboard #912."); }, { dur: 0.8 });
  toastOff(T + 14.6);
  camera(T + 12.6, 1, null, 0.8);

  // ---------- Scene 4: one list across GitHub, GitLab and Bitbucket ----------
  T = 64.2;
  at(T, function () { inbox({ list: ["ledger", "mobile"], needs: 2, prog: 1, ready: 3 }); setHTML(".d-toastslot", ""); });
  go(T + 1.2, "[data-hit=mbicon]", function () { popOpen({ needs: [{ g: D.ledgerG, i: D.ledgerI }, { g: D.mobileG, i: D.mobileI }], progress: true, inbox: 2 }); }, { dur: 0.9 });
  camera(T + 1.8, 1.3, ".d-pop .d-pchips", 0.9);
  var arrivals = [
    { g: { id: "wd", prov: "gh", title: "Dark mode for the settings panel", repo: "harborline/web-dashboard #918" }, i: { id: "wd", meta: "Review requested &middot; now", title: "Review requested", btn: "Review" } },
    { g: { id: "gl2", prov: "gl", title: "Round FX before settlement", repo: "harborline/ledger !221" }, i: { id: "gl2", meta: "Blocking comment &middot; now", title: "Joon-ho requested changes", btn: "Fix now", btnClass: "tint" } },
    { g: { id: "bb2", prov: "bb", title: "Remember last payment method", repo: "harborline/mobile-app #356" }, i: { id: "bb2", meta: "Reviewer question &middot; now", title: "New review question", btn: "Draft reply" } }
  ];
  arrivals.forEach(function (a, n) {
    at(T + 3.0 + n * 1.5, function () {
      var rows = q(".d-pneedrows"); if (!rows) return;
      rows.insertAdjacentHTML("afterbegin", V.popGroup(a.g) + V.popItem(a.i));
      rows.children[0].classList.add("enter"); rows.children[1].classList.add("enter");
      var c = q(".d-pneeds"); c.textContent = String(3 + n); c.classList.remove("tick"); c.offsetWidth; c.classList.add("tick");
      var ib = q(".d-pinbox"); ib.textContent = String(3 + n);
    });
  });
  move(T + 8.0, '[data-hit="pbtn-bb2"]', 0.9);
  hover(T + 8.0, '[data-hit="pbtn-bb2"]');
  go(T + 9.6, "[data-hit=mbicon]", popClose, { dur: 0.9 });
  camera(T + 10.2, 1, null, 0.9);
  var DURATION = T + 12.0;

  events.sort(function (a, b) { return a.t - b.t; });
  moves.sort(function (a, b) { return a.t - b.t; });
  cams.sort(function (a, b) { return a.t - b.t; });

  // ---------- Playback ----------
  var applied = 0, cursorPos = { x: 760, y: 560 }, cursorEl, start = { x: 760, y: 560 };
  function reset() {
    cam.innerHTML = V.screen();
    cursorEl = q(".d-cursor");
    applied = 0; camState = { s: 1, cx: W / 2, cy: H / 2 };
    moves.forEach(function (m) { m.from = null; m.to = null; });
    cams.forEach(function (c) { c.from = null; c.to = null; });
    types.forEach(function (ty) { ty.n = -1; });
    cursorPos = { x: start.x, y: start.y };
  }
  function cursorAt(t) {
    var prev = start;
    for (var i = 0; i < moves.length; i++) {
      var m = moves[i], s0 = m.t - m.dur;
      if (t < s0) break;
      if (!m.from) m.from = { x: prev.x, y: prev.y };
      if (!m.to) m.to = center(m.target, m.dx, m.dy) || m.from;
      if (t < m.t) {
        var p = ease((t - s0) / m.dur), dx = m.to.x - m.from.x, dy = m.to.y - m.from.y, len = Math.hypot(dx, dy) || 1, arc = Math.sin(Math.PI * p) * Math.min(60, len * 0.12);
        return { x: m.from.x + dx * p - (dy / len) * arc, y: m.from.y + dy * p + (dx / len) * arc };
      }
      prev = m.to;
    }
    return prev;
  }
  function camAt(t) {
    var prev = { s: 1, cx: W / 2, cy: H / 2 };
    for (var i = 0; i < cams.length; i++) {
      var c = cams[i];
      if (t < c.t) break;
      if (!c.from) c.from = { s: prev.s, cx: prev.cx, cy: prev.cy };
      if (!c.to) {
        var f = c.focus ? center(c.focus) : null;
        c.to = { s: c.s, cx: f ? f.x : W / 2, cy: f ? f.y : H / 2 };
      }
      if (t < c.t + c.dur) {
        var p = ease((t - c.t) / c.dur);
        return { s: c.from.s + (c.to.s - c.from.s) * p, cx: c.from.cx + (c.to.cx - c.from.cx) * p, cy: c.from.cy + (c.to.cy - c.from.cy) * p };
      }
      prev = c.to;
    }
    return prev;
  }
  function render(t) {
    while (applied < events.length && events[applied].t <= t) { events[applied].fn(t); applied++; }
    types.forEach(function (ty) {
      if (t < ty.t0) return;
      var n = Math.round(Math.min(1, (t - ty.t0) / (ty.t1 - ty.t0)) * ty.text.length);
      if (n !== ty.n) { var el = q(ty.sel); if (el) { el.textContent = ty.text.slice(0, n); ty.n = n; } }
    });
    camState = camAt(t);
    var tr = camTranslate(camState);
    cam.style.transform = "translate(" + tr.x.toFixed(2) + "px," + tr.y.toFixed(2) + "px) scale(" + camState.s.toFixed(4) + ")";
    cursorPos = cursorAt(t);
    cursorEl.style.transform = "translate(" + cursorPos.x.toFixed(1) + "px," + cursorPos.y.toFixed(1) + "px)";
  }
  function seek(t) { reset(); render(t); }

  var time = 0, last = 0, playing = false, onScreen = true, raf = 0;
  function frame(now) {
    if (!playing) return;
    var dt = last ? Math.min(0.25, (now - last) / 1000) : 0; last = now;
    var nt = time + dt;
    if (nt >= DURATION) { nt = 0; reset(); }
    time = nt; render(time);
    raf = requestAnimationFrame(frame);
  }
  window.MCDemo = { time: function () { return time; }, seek: seek, state: function () { return { playing: playing, onScreen: onScreen, hidden: document.hidden }; } };
  function play() { if (playing || reduce || !onScreen || document.hidden) return; playing = true; last = 0; raf = requestAnimationFrame(frame); }
  function pause() { playing = false; cancelAnimationFrame(raf); }

  // Frame checks: no CSS transitions or animations, so the frame shows the settled state at t.
  if (params.has("t")) { screen.classList.add("still"); seek(parseFloat(params.get("t")) || 0); return; }
  if (reduce) { screen.classList.add("still"); seek(7.6); return; }
  reset(); render(0);
  if ("IntersectionObserver" in window) {
    new IntersectionObserver(function (e) { onScreen = e[0].isIntersecting; if (onScreen) play(); else pause(); }, { threshold: 0.15 }).observe(host);
  }
  document.addEventListener("visibilitychange", function () { if (document.hidden) pause(); else play(); });
  play();

  // ---------- Debug view ----------
  function debugView(name) {
    var wrap = document.createElement("div");
    wrap.className = "demo-screen";
    wrap.style.cssText = "position:fixed;left:0;top:0;z-index:9999;width:1360px;height:860px;transform:none;pointer-events:auto";
    var d = V.D;
    if (name === "popover") {
      wrap.style.width = "440px"; wrap.style.height = "718px";
      wrap.innerHTML = V.popover({ needs: [{ g: d.promoG, i: d.promoI }, { g: d.ledgerG, i: d.ledgerI }, { g: d.mobileG, i: d.mobileI }], progress: true, inbox: 6, count: 6 });
      wrap.firstChild.style.cssText = "left:0;top:0";
      wrap.firstChild.classList.add("on");
    } else {
      var win = '<div class="d-win" style="left:0;top:0;width:1360px;height:860px;border-radius:0;box-shadow:none"><div class="d-lights"><i></i><i></i><i></i></div><div class="d-winbody">';
      var inner = "";
      var task = { title: "Address Tom&aacute;s's review", status: "wait", prov: "gh", provName: "GitHub", repo: "harborline/checkout-api", num: "#1287", file: "discount.go:139", taskId: "mc_pr0m07", agent: "claude" };
      if (name === "inbox") inner = V.inboxView({ list: ["promo", "ledger", "mobile"], sel: "promo", detail: "promo", needs: 6 });
      if (name === "handoff") inner = V.taskView(task);
      if (name === "working") { task.status = "prog"; inner = V.taskView(task).replace(/<div class="d-tr d-handoff">[\s\S]*$/, V.workingCard({ agentName: "Claude Code" }) + "</div></div>"); }
      if (name === "result") inner = V.resultView();
      wrap.innerHTML = win + inner + "</div></div>";
      if (name === "handoff") wrap.querySelector(".d-cmdtext").textContent = CMD("mc_pr0m07");
    }
    document.body.appendChild(wrap);
    window.scrollTo(0, 0);
  }
})();
