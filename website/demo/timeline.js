// Hero demo: MergeCue's window on the page at (near) 1:1, playing four stories like a screen recording: a scripted
// cursor at human speed, human typing, the app's own transitions. Around it, satellite windows (notifications, the
// agent's terminal calling MergeCue MCP, the checks, the menu bar popover) follow the same story; they slide out from
// behind the window as the page scrolls down and tuck back when it scrolls up.
// Deterministic and seekable: ?t=<seconds> shows that frame, paused, with the satellites out (frame checks);
// ?view=<name> shows one replica at 1:1 (see debugView). Desktop only (min-width 901px); paused off-screen and in a
// hidden tab; a still frame under reduced motion.
(function () {
  "use strict";

  var V = window.MCDemoViews, T = window.MCDemoTask, St = window.MCDemoSat;
  var params = new URLSearchParams(location.search);
  if (!V || !T || !St) return;
  if (params.get("view")) { debugView(params.get("view")); return; }

  var host = document.querySelector(".hero-stage");
  if (!host) return;
  if (!window.matchMedia("(min-width: 901px)").matches && !params.has("t")) return;
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var W = 1360, H = 860, S = T.S;

  // ---------- Stage ----------
  host.hidden = false;
  host.closest(".hero").classList.add("has-stage");
  var scaler = document.createElement("div");
  scaler.className = "st-scaler";
  var space = document.createElement("div");
  space.className = "demo-screen st-space";
  scaler.appendChild(space);
  host.appendChild(scaler);
  var scale = 1;
  function fit() {
    scale = Math.max(0.8, Math.min(1, (window.innerWidth - 420) / W));
    space.style.transform = "scale(" + scale + ")";
    scaler.style.width = W * scale + "px";
    scaler.style.height = H * scale + "px";
  }

  function q(sel) { return space.querySelector(sel); }
  function setHTML(sel, html) { var el = q(sel); if (el) el.innerHTML = html; return el; }
  function on(sel, yes) { var el = q(sel); if (el) el.classList.toggle("on", yes !== false); return el; }

  // Seeded jitter, so every run (and every ?t= frame) is the same.
  var seed = 7;
  function rnd() { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }

  // ---------- Timeline model ----------
  var events = [], moves = [], types = [];
  function at(t, fn) { events.push({ t: t, fn: fn }); }
  // Cursor travel at a human pace: longer moves take longer, with a little arc.
  var lastArrive = 0;
  function move(t, target, opt) { opt = opt || {}; moves.push({ t: t, target: target, dur: opt.dur, dx: opt.dx || 0, dy: opt.dy || 0 }); }
  function hover(t, sel, yes) { at(t, function () { var el = q(sel); if (el) el.classList.toggle("hover", yes !== false); }); }
  function press(t, sel, fn) {
    at(t, function (now) { q(".d-cursor").classList.add("down"); var el = q(sel); if (el) el.classList.add("down"); if (now - t < 0.4) ripple(); });
    at(t + 0.14, function () { q(".d-cursor").classList.remove("down"); var el = q(sel); if (el) el.classList.remove("down", "hover"); if (fn) fn(); });
  }
  // Moves to `sel`, rests a moment (people do), clicks; `fn` runs on release.
  function click(t, sel, fn, opt) {
    opt = opt || {};
    move(t, sel, opt);
    hover(t, sel);
    press(t + (opt.wait == null ? 0.32 : opt.wait), sel, fn);
  }
  // Typed text: ~14 characters per second with jitter, longer after punctuation.
  function type(t0, sel, text, cps) {
    var times = [], t = t0;
    for (var i = 0; i < text.length; i++) {
      var c = text[i];
      t += (1 / (cps || 14)) * (0.65 + rnd() * 0.7);
      if (/[,.:;!?]/.test(text[i - 1] || "")) t += 0.22;
      times.push(t);
    }
    types.push({ sel: sel, text: text, times: times, n: -1 });
    return t;
  }
  function ripple() {
    var r = document.createElement("span");
    r.className = "d-ripple"; r.style.left = cursorPos.x + "px"; r.style.top = cursorPos.y + "px";
    space.appendChild(r); setTimeout(function () { r.remove(); }, 600);
  }

  // ---------- Main window helpers ----------
  var body = function () { return q(".d-winbody"); };
  function mount(html, fade) {
    var b = body(); b.innerHTML = html;
    if (fade) { b.classList.remove("swap"); void b.offsetWidth; b.classList.add("swap"); }
  }
  function inbox(st, fade) { mount(V.inboxView(st), fade); }
  function task(key, stage, fade) { mount(T.taskView(key, stage), fade); }
  function review(key, applied, fade) { mount('<div class="d-review">' + T.reviewView(key, applied) + "</div>", fade); }
  function banner(text) { setHTML(".d-bannerslot", T.banner(text)); var b = q(".d-banner"); void b.offsetWidth; b.classList.add("on"); }
  function bannerOff() { on(".d-banner", false); }
  function sheet(html) { setHTML(".d-sheetslot", html); on(".d-dim"); var s = q(".d-sheetslot").firstChild; void s.offsetWidth; s.classList.add("on"); }
  function sheetClose() { on(".d-dim", false); on(".d-sheet", false); }
  function menu(batch) {
    var b = q("[data-hit=publish]"), slot = q(".d-menuslot");
    if (!b || !slot) return;
    var c = local(b);
    slot.style.left = (c.x - 70) + "px"; slot.style.top = (c.y + 24) + "px";
    slot.innerHTML = T.publishMenu(batch); var m = slot.firstChild; void m.offsetWidth; m.classList.add("on");
  }
  function menuClose() { setHTML(".d-menuslot", ""); }
  function status(st) { setHTML(".d-tstatus", T.statusPill(st)); var p = q(".d-tstatus"); if (p) { p.classList.remove("tick"); void p.offsetWidth; p.classList.add("tick"); } }
  function working(key) { var s = q(".d-tslot"); s.innerHTML = T.workingCard(S[key]); s.firstChild.classList.add("fadein"); }
  function phase(key, i, files, acts) {
    var p = S[key].phases[i];
    space.querySelectorAll("[data-ph]").forEach(function (el) { var n = +el.getAttribute("data-ph"); el.classList.toggle("on", n <= i); el.classList.toggle("cur", n === i); });
    var pill = q(".d-runpill"); if (pill) { pill.textContent = p[0]; pill.classList.remove("tick"); void pill.offsetWidth; pill.classList.add("tick"); }
    setHTML(".d-runtext", p[1]);
    if (files) setHTML(".d-chgfiles", files);
    if (acts) setHTML(".d-actn", acts);
  }
  function local(el) {
    var r = el.getBoundingClientRect(), b = space.getBoundingClientRect();
    return { x: (r.left + r.width / 2 - b.left) / scale, y: (r.top + r.height / 2 - b.top) / scale, w: r.width / scale, h: r.height / scale };
  }

  // ---------- Satellites ----------
  function notify(n) {
    var stack = q(".nt-stack"); if (!stack) return;
    stack.insertAdjacentHTML("afterbegin", St.note(n));
    var c = stack.firstChild; c.classList.add("in");
    while (stack.children.length > 3) stack.lastChild.remove();
  }
  function ciShow(k) { var el = q(".ci-in"); if (!el) return; el.innerHTML = St.ciBody(k); el.classList.remove("fadein"); void el.offsetWidth; el.classList.add("fadein"); }
  function popShow(st) {
    var el = q(".sat-popin"); if (!el) return;
    el.innerHTML = V.popover(st); el.firstChild.classList.add("on");
    if (st.hl) { var r = el.querySelector('[data-id="i-' + st.hl + '"]'); if (r) r.classList.add("hl"); }
    if (st.enter) { var e = el.querySelector('[data-k="' + st.enter + '"]'); if (e) e.classList.add("enter"); }
  }
  // Terminal: a session header, then lines that stream in (agent output) at ~45 characters per second.
  var termLines = [];
  function termOpen(t, agent, cwd) {
    at(t, function () {
      setHTML(".sat-term .tt", "~/Code/" + cwd + " &middot; " + (agent === "codex" ? "codex" : "claude"));
      setHTML(".tm-lines", '<div class="tm-head">' + (agent === "codex" ? V.Mk.codexW + "<b>Codex CLI</b>" : V.Mk.claude + "<b>Claude Code</b>") + "<span>MCP: mergecue connected</span></div>");
      setHTML(".tm-typed", ""); setHTML(".tm-foot", agent === "codex" ? "gpt-5-codex &middot; ~/Code/" + cwd : "~/Code/" + cwd + " &middot; mergecue MCP");
      q(".sat-term").classList.add("live");
    });
  }
  function termLine(t, cls, text, cps) {
    var id = "tl" + termLines.length;
    termLines.push(id);
    at(t, function () { var box = q(".tm-lines"); if (box) { box.insertAdjacentHTML("beforeend", '<div class="tm-l ' + cls + '" id="' + id + '"></div>'); } });
    var dec = document.createElement("textarea"); dec.innerHTML = text.replace(/<[^>]+>/g, "");
    var plain = dec.value, end = t, times = [];
    for (var i = 0; i < plain.length; i++) { end += 1 / (cps || 45); times.push(end); }
    types.push({ sel: "#" + id, text: plain, html: text, times: times, n: -1 });
    return end;
  }

  // ---------- Stories ----------
  var POP0 = { needs: ["ledger", "mobile"], count: 5, inbox: 5 };
  var t0;

  // 1. Tomás's change request on GitHub → Fix now → Claude Code → patch review → apply → reply approved.
  t0 = 0;
  at(t0, function () {
    inbox({ list: ["ledger", "mobile"], needs: 5, inboxCount: 5 });
    popShow(POP0); ciShow("promo");
    setHTML(".nt-stack", ""); setHTML(".tm-lines", ""); setHTML(".tm-typed", ""); q(".sat-term").classList.remove("live");
    setHTML(".sat-term .tt", "~/Code/checkout-api"); setHTML(".tm-foot", "");
  });
  at(t0 + 1.2, function () {
    inbox({ list: ["promo", "ledger", "mobile"], needs: 6 });
    var g = q('[data-g="promo"]'); if (g) g.classList.add("enter");
    var n = q(".d-sneeds"); if (n) n.classList.add("tick");
    notify({ title: "Tom&aacute;s requested changes", body: "harborline/checkout-api #1287 &middot; &ldquo;This discounts the tax too: Promo.Apply runs on the taxed amount&hellip;&rdquo;" });
    popShow({ needs: ["promo", "ledger", "mobile"], count: 6, inbox: 6, enter: "promo" });
  });
  click(t0 + 3.4, '[data-id="wi-promo"] .d-ttl', function () {
    inbox({ list: ["promo", "ledger", "mobile"], sel: "promo", detail: "promo" });
    q(".d-detail").classList.add("fadein");
  }, { dx: -40 });
  move(t0 + 5.4, ".d-cm p", { dx: -40, dy: -8 });
  move(t0 + 7.6, ".d-cm p", { dx: 110, dy: 22 });
  click(t0 + 9.4, "[data-hit=bigfix]", function () { task("promo", "wait", true); });
  move(t0 + 11.4, ".d-cmd", { dx: 40, dy: 10 });
  click(t0 + 13.2, "[data-hit=openagent]", null);
  termOpen(t0 + 13.8, "claude", "checkout-api");
  var tt = termLine(t0 + 14.0, "u", "&gt; " + T.CMD("mc_pr0m07"), 70);
  at(t0 + 14.6, function () { status("prog"); working("promo"); phase("promo", 0, null, "1"); });
  tt = termLine(tt + 0.4, "c", '<b>mergecue.claim_task</b>(task: "mc_pr0m07")', 48);
  tt = termLine(tt + 0.1, "r", "claimed &middot; lease until 13:55", 48);
  tt = termLine(tt + 0.3, "c", "<b>mergecue.get_thread</b>()", 48);
  tt = termLine(tt + 0.1, "r", "Tom&aacute;s: &ldquo;This discounts the tax too&hellip;&rdquo;", 48);
  tt = termLine(tt + 0.3, "c", "<b>mergecue.get_diff</b>(path: &quot;internal/pricing/discount.go&quot;)", 48);
  at(tt, function () { phase("promo", 1, null, "2"); });
  tt = termLine(tt + 0.6, "c", "<b>Update</b>(internal/pricing/discount.go)  +6 &minus;6", 48);
  at(tt, function () { phase("promo", 2, "internal/pricing/discount.go", "3"); });
  tt = termLine(tt + 0.4, "c", "<b>Update</b>(internal/pricing/discount_test.go)  +18", 48);
  tt = termLine(tt + 0.4, "c", "<b>Bash</b>(go test ./internal/pricing/...)", 48);
  at(tt, function () { phase("promo", 3, "internal/pricing/discount.go, internal/pricing/discount_test.go", "5"); });
  tt = termLine(tt + 1.0, "r ok", "ok  internal/pricing  0.41s  63 passed", 48);
  tt = termLine(tt + 0.2, "c", "<b>mergecue.report_tests</b>(passed: 63)", 48);
  at(tt, function () { phase("promo", 4, null, "6"); });
  tt = termLine(tt + 0.4, "c", "<b>mergecue.submit_result</b>(summary, reply)", 48);
  tt = termLine(tt + 0.1, "r ok", "Ready for review. Nothing pushed or posted.", 48);
  var tReady = tt + 0.5, tStill = tReady + 2.5;
  at(tReady, function () {
    review("promo", false, true);
    notify({ title: "Patch ready for review", body: "Claude Code &middot; harborline/checkout-api #1287 &middot; 63 tests passed" });
  });
  move(tReady + 1.6, ".d-lines.rv div:nth-child(10)", { dx: 60 });
  move(tReady + 3.6, ".d-rbox .q", { dx: -20 });
  click(tReady + 5.6, "[data-hit=apply]", function () {
    review("promo", true); banner(S.promo.applied);
  });
  at(tReady + 8.2, bannerOff);
  click(tReady + 8.6, "[data-hit=publish]", function () { menu(false); });
  click(tReady + 9.6, "[data-hit=m-post]", function () { menuClose(); sheet(T.approvalSheet("promo")); }, { dur: 0.45, wait: 0.25 });
  move(tReady + 11.6, ".d-approve .q", { dx: 60 });
  click(tReady + 13.4, "[data-hit=postreply]", function () {
    sheetClose();
  });
  at(tReady + 13.8, function () {
    setHTML(".d-sheetslot", ""); task("promo", "done", true); banner(S.promo.posted);
    notify({ title: "Reply posted", body: "@tomasherrera on harborline/checkout-api #1287" });
    popShow(POP0);
  });
  at(tReady + 17.2, bannerOff);

  // 2. Red CI on GitLab → Investigate with AI → Codex → patch ready.
  t0 = tReady + 18.0;
  at(t0, function () {
    inbox({ list: ["promo", "ledger", "mobile"], needs: 5, prog: 0, ready: 3 }, true);
    var p = q('[data-g="promo"]'); if (p) p.remove();
    ciShow("ledger");
    notify({ title: "CI failed on harborline/ledger !214", body: "test:unit &middot; 1 of 34 tests failed &middot; Batch multi-currency payouts" });
    popShow({ needs: ["ledger", "mobile"], count: 5, inbox: 5, hl: "ledger" });
  });
  click(t0 + 2.0, '[data-id="wi-ledger"] .d-ttl', function () {
    inbox({ list: ["ledger", "mobile"], sel: "ledger", detail: "ledger", needs: 5, prog: 0, ready: 3 });
    q(".d-detail").classList.add("fadein");
  }, { dx: -30 });
  move(t0 + 4.2, ".d-log", { dx: -60, dy: 8 });
  click(t0 + 6.6, "[data-hit=bigfix]", function () { task("ledger", "wait", true); });
  click(t0 + 9.0, "[data-hit=openagent]", null);
  termOpen(t0 + 9.6, "codex", "ledger");
  tt = termLine(t0 + 9.8, "u", "&gt; " + T.CMD("mc_c1jpy4"), 70);
  at(t0 + 10.4, function () { status("prog"); working("ledger"); phase("ledger", 0, null, "1"); });
  tt = termLine(tt + 0.4, "c", "&bull; Called <b>mergecue.claim_task</b>({&quot;task&quot;:&quot;mc_c1jpy4&quot;})", 48);
  tt = termLine(tt + 0.3, "c", "&bull; Called <b>mergecue.get_ci_failure</b>({&quot;check&quot;:&quot;test:unit&quot;})", 48);
  tt = termLine(tt + 0.1, "r", "AssertionError: assert '125000.00' == '125000'", 48);
  at(tt, function () { phase("ledger", 1, null, "2"); });
  tt = termLine(tt + 0.6, "c", "&bull; Edited ledger/settlement/payout.py  +6 &minus;2", 48);
  at(tt, function () { phase("ledger", 2, "ledger/settlement/payout.py", "3"); });
  tt = termLine(tt + 0.5, "c", "&bull; Ran <b>pytest tests/settlement -q</b>", 48);
  at(tt, function () { phase("ledger", 3, "ledger/settlement/payout.py, tests/settlement/test_batch.py", "5"); });
  tt = termLine(tt + 1.0, "r ok", "37 passed in 3.98s", 48);
  tt = termLine(tt + 0.2, "c", "&bull; Called <b>mergecue.report_tests</b>, <b>mergecue.submit_result</b>", 48);
  at(tt, function () { phase("ledger", 4, null, "6"); });
  tReady = tt + 0.8;
  at(tReady, function () { review("ledger", false, true); ciShow("ledgerFixed"); notify({ title: "Patch ready for review", body: "Codex CLI &middot; harborline/ledger !214 &middot; 37 tests passed" }); });
  move(tReady + 1.6, ".d-lines.rv div:nth-child(11)", { dx: 80 });
  move(tReady + 4.0, ".d-rbox ul", { dx: 0 });
  click(tReady + 6.2, "[data-hit=apply]", function () { review("ledger", true); banner("Patch applied to ~/Code/ledger."); });
  at(tReady + 9.0, bannerOff);

  // 3. Fix all on web-dashboard #912: one task for five items, four replies approved together.
  t0 = tReady + 10.0;
  at(t0, function () {
    inbox({ list: ["promo", "ledger", "mobile"], needs: 4, prog: 0, ready: 3 }, true);
    var p = q('[data-g="promo"]'); if (p) p.remove();
    ciShow("dash");
    popShow({ needs: ["mobile"], count: 4, inbox: 4 });
  });
  click(t0 + 1.8, "[data-hit=search]", function () { var s = q(".d-search"); s.classList.add("typed"); setHTML(".d-q", '<span class="tq"></span><span class="tcaret"></span>'); });
  var tType = type(t0 + 2.4, ".d-q .tq", "payouts");
  at(tType + 0.5, function () {
    var main = q(".d-main"); if (!main) return;
    main.outerHTML = V.inboxMain({ list: ["ledger", "dash"], needs: 4, prog: 0, ready: 3, query: "payouts" });
    var g = q('[data-g="dash"]'); if (g) g.classList.add("enter");
  });
  click(tType + 2.3, '[data-id="wi-dashCI"] .d-ttl', function () {
    inbox({ list: ["ledger", "dash"], sel: "dashCI", detail: "dash", needs: 4, prog: 0, ready: 3, query: "payouts" });
    q(".d-detail").classList.add("fadein");
  }, { dx: -30 });
  click(tType + 4.6, "[data-hit=fixall]", function () { task("dash", "wait", true); });
  click(tType + 7.0, "[data-hit=openagent]", null);
  termOpen(tType + 7.6, "claude", "web-dashboard");
  tt = termLine(tType + 7.8, "u", "&gt; " + T.CMD("mc_f1xa11"), 70);
  at(tType + 8.4, function () { status("prog"); working("dash"); phase("dash", 0, null, "1"); });
  tt = termLine(tt + 0.4, "c", '<b>mergecue.claim_task</b>(task: "mc_f1xa11")  covers 5 items', 48);
  tt = termLine(tt + 0.3, "c", "<b>mergecue.get_thread</b> &times; 4, <b>mergecue.get_ci_failure</b>", 48);
  at(tt, function () { phase("dash", 1, null, "2"); });
  tt = termLine(tt + 0.5, "c", "<b>Update</b>(src/payouts/PayoutsTable.tsx, exportCsv.ts, server/routes/payouts.ts)", 48);
  at(tt, function () { phase("dash", 2, "src/payouts/PayoutsTable.tsx, src/payouts/exportCsv.ts, server/routes/payouts.ts", "4"); });
  tt = termLine(tt + 0.4, "c", "<b>Bash</b>(npm run test:payouts)", 48);
  at(tt, function () { phase("dash", 3, null, "5"); });
  tt = termLine(tt + 0.9, "r ok", "27 passed &middot; e2e export test passes again", 48);
  tt = termLine(tt + 0.2, "c", "<b>mergecue.submit_result</b>(4 replies, one per thread)", 48);
  at(tt, function () { phase("dash", 4, null, "6"); });
  tReady = tt + 0.8;
  at(tReady, function () { review("dash", false, true); ciShow("dashFixed"); notify({ title: "Fix all ready for review", body: "Claude Code &middot; harborline/web-dashboard #912 &middot; 5 items, 4 replies" }); });
  move(tReady + 1.6, ".d-rbox.covers .cov:nth-child(3)", { dx: -40 });
  click(tReady + 4.0, "[data-hit=apply]", function () { review("dash", true); banner("Patch applied to ~/Code/web-dashboard."); });
  at(tReady + 6.4, bannerOff);
  click(tReady + 6.8, "[data-hit=publish]", function () { menu(true); });
  click(tReady + 7.8, "[data-hit=m-post]", function () { menuClose(); sheet(T.batchSheet()); }, { dur: 0.45, wait: 0.25 });
  move(tReady + 9.6, ".d-rep[data-rep='1'] .a", { dx: 40 });
  at(tReady + 10.6, function () { var l = q(".d-repsc"); if (l) l.style.transform = "translateY(-240px)"; });
  move(tReady + 11.6, ".d-rep[data-rep='3'] .a", { dx: 40, dur: 0.7 });
  click(tReady + 13.4, "[data-hit=postall]", function () { sheetClose(); });
  at(tReady + 13.8, function () {
    setHTML(".d-sheetslot", ""); banner(S.dash.posted);
    notify({ title: "4 replies posted", body: "harborline/web-dashboard #912 &middot; Ingrid, Rahul, Amara" });
  });
  at(tReady + 16.6, bannerOff);

  // 4. Aiko's question on Bitbucket: the patch is ready; apply it and approve the reply.
  t0 = tReady + 17.4;
  at(t0, function () {
    review("card", false, true); ciShow("card");
    notify({ title: "Patch ready for review", body: "Claude Code &middot; harborline/mobile-app #356 &middot; Aiko's question" });
    popShow({ needs: ["mobile"], count: 4, inbox: 4 });
  });
  move(t0 + 1.4, ".d-lines.rv div:nth-child(6)", { dx: 40 });
  move(t0 + 3.4, ".d-rbox .q", { dx: -10 });
  click(t0 + 5.4, "[data-hit=apply]", function () { review("card", true); banner(S.card.applied); });
  at(t0 + 7.8, bannerOff);
  click(t0 + 8.2, "[data-hit=publish]", function () { menu(false); });
  click(t0 + 9.2, "[data-hit=m-post]", function () { menuClose(); sheet(T.approvalSheet("card")); }, { dur: 0.45, wait: 0.25 });
  click(t0 + 12.2, "[data-hit=postreply]", function () { sheetClose(); });
  at(t0 + 12.6, function () {
    setHTML(".d-sheetslot", ""); task("card", "done", true); banner(S.card.posted);
    notify({ title: "Reply posted", body: "@aiko.t on harborline/mobile-app #356" });
  });
  at(t0 + 16.0, bannerOff);
  var DURATION = t0 + 17.5;

  events.sort(function (a, b) { return a.t - b.t; });
  moves.sort(function (a, b) { return a.t - b.t; });

  // ---------- Playback ----------
  var applied = 0, cursorPos = { x: 700, y: 520 }, start = { x: 700, y: 520 }, cursorEl;
  function build() {
    space.innerHTML = '<div class="st-sats">' + St.ci() + St.pop() + "</div>" + '<div class="st-front">' + St.notes() + St.term() + "</div>" +
      '<div class="d-win st-win"><div class="d-aurora"></div><div class="d-lights"><i></i><i></i><i></i></div><div class="d-winbody"></div>' +
      '<div class="d-dim"></div><div class="d-sheetslot"></div><div class="d-bannerslot"></div><div class="d-menuslot"></div></div>' +
      '<div class="d-cursor"><svg viewBox="0 0 28 36"><path d="M4.5 3.2v23.6l5.9-5.6 3.9 9.1 3.9-1.7-3.9-8.9h8.2z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg></div>';
    cursorEl = q(".d-cursor");
  }
  function reset() {
    build();
    applied = 0;
    moves.forEach(function (m) { m.from = null; m.to = null; });
    types.forEach(function (ty) { ty.n = -1; });
    cursorPos = { x: start.x, y: start.y };
    satellites(lastP, true);
  }
  function ease(p) { return p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2; }
  function cursorAt(t) {
    var prev = start;
    for (var i = 0; i < moves.length; i++) {
      var m = moves[i];
      if (!m.to && t >= m.t - 1.6) {
        var el = q(m.target);
        if (el) { var c = local(el); m.to = { x: c.x + m.dx, y: c.y + m.dy }; }
      }
      if (!m.from) m.from = { x: prev.x, y: prev.y };
      var to = m.to || m.from;
      if (m.dur == null) { var d = Math.hypot(to.x - m.from.x, to.y - m.from.y); m.dur = Math.min(1.5, 0.45 + d / 900); }
      var s0 = m.t - m.dur;
      if (t < s0) break;
      if (t < m.t) {
        var p = ease((t - s0) / m.dur), dx = to.x - m.from.x, dy = to.y - m.from.y, len = Math.hypot(dx, dy) || 1, arc = Math.sin(Math.PI * p) * Math.min(40, len * 0.08);
        return { x: m.from.x + dx * p - (dy / len) * arc, y: m.from.y + dy * p + (dx / len) * arc };
      }
      prev = to;
    }
    return prev;
  }
  function render(t) {
    while (applied < events.length && events[applied].t <= t) { events[applied].fn(t); applied++; }
    types.forEach(function (ty) {
      if (t < ty.times[0] - 0.001) return;
      var n = 0; while (n < ty.times.length && ty.times[n] <= t) n++;
      if (n !== ty.n) {
        var el = q(ty.sel);
        if (el) {
          if (ty.html && n === ty.times.length) el.innerHTML = ty.html; else el.textContent = ty.text.slice(0, n);
          ty.n = n;
          var box = el.closest(".tm-lines"); if (box) box.scrollTop = box.scrollHeight;
        }
      }
    });
    cursorPos = cursorAt(t);
    cursorEl.style.transform = "translate(" + cursorPos.x.toFixed(1) + "px," + cursorPos.y.toFixed(1) + "px)";
  }
  function seek(t) { reset(); render(t); }

  // ---------- Satellites follow the scroll ----------
  // p = 0: tucked behind the window; p = 1: out at their places. Reversible, rAF-throttled.
  // [dx, dy] when tucked, and whether the window covers it (behind) or it fades in front of the window.
  var SAT = { ".sat-pop": [250, 40, 1], ".sat-ci": [-250, -30, 1], ".sat-notes": [-180, 30, 0], ".sat-term": [220, -50, 0] };
  var lastP = -1;
  function satellites(p, force) {
    if (!force && Math.abs(p - lastP) < 0.002) return;
    lastP = p;
    var e = p * p * (3 - 2 * p);
    Object.keys(SAT).forEach(function (sel, i) {
      var el = q(sel); if (!el) return;
      var k = 1 - Math.min(1, Math.max(0, e * 1.15 - i * 0.05));
      el.style.transform = "translate(" + (SAT[sel][0] * k).toFixed(1) + "px," + (SAT[sel][1] * k).toFixed(1) + "px) scale(" + (1 - 0.06 * k).toFixed(4) + ")";
      el.style.opacity = SAT[sel][2] ? "1" : Math.min(1, Math.max(0, ((1 - k) - 0.4) / 0.45)).toFixed(3);
    });
  }
  var ticking = false;
  function onScroll() {
    if (ticking) return; ticking = true;
    requestAnimationFrame(function () {
      ticking = false;
      var r = scaler.getBoundingClientRect(), vh = window.innerHeight;
      satellites(Math.min(1, Math.max(0, (vh - r.top - vh * 0.42) / (vh * 0.38))));
    });
  }

  var time = 0, last = 0, playing = false, onScreen = true, raf = 0;
  function frame(now) {
    if (!playing) return;
    var dt = last ? Math.min(0.1, (now - last) / 1000) : 0; last = now;
    var nt = time + dt;
    if (nt >= DURATION) { nt = 0; reset(); }
    time = nt; render(time);
    raf = requestAnimationFrame(frame);
  }
  function play() { if (playing || reduce || !onScreen || document.hidden) return; playing = true; last = 0; raf = requestAnimationFrame(frame); }
  function pause() { playing = false; cancelAnimationFrame(raf); }
  window.MCDemo = { time: function () { return time; }, seek: seek, duration: DURATION, satellites: satellites };

  fit();
  window.addEventListener("resize", function () { fit(); onScroll(); }, { passive: true });
  if (params.has("t")) { space.classList.add("still"); lastP = 1; seek(parseFloat(params.get("t")) || 0); satellites(1, true); return; }
  if (reduce) { space.classList.add("still"); lastP = 1; seek(tStill); satellites(1, true); return; }
  lastP = 0; reset(); render(0); onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });
  if ("IntersectionObserver" in window) {
    new IntersectionObserver(function (e) { onScreen = e[0].isIntersecting; if (onScreen) play(); else pause(); }, { threshold: 0.1 }).observe(host);
  }
  document.addEventListener("visibilitychange", function () { if (document.hidden) pause(); else play(); });
  play();

  // ---------- Debug: one view at 1:1 ----------
  function debugView(name) {
    var wrap = document.createElement("div");
    wrap.className = "demo-screen";
    wrap.style.cssText = "position:fixed;left:0;top:0;z-index:9999;width:1360px;height:860px;transform:none";
    var win = function (inner) { return '<div class="d-win" style="left:0;top:0;border-radius:0;box-shadow:none"><div class="d-aurora"></div><div class="d-lights"><i></i><i></i><i></i></div><div class="d-winbody">' + inner + "</div></div>"; };
    if (name === "popover") { wrap.style.width = "440px"; wrap.style.height = "718px"; wrap.innerHTML = V.popover({ count: 6 }); wrap.firstChild.style.cssText = "left:0;top:0;border-radius:0;box-shadow:none"; wrap.firstChild.classList.add("on"); }
    else if (name === "inbox") wrap.innerHTML = win(V.inboxView({ list: ["promo", "ledger", "mobile"], sel: "promo", detail: "promo" }));
    else if (name === "inbox-ci") wrap.innerHTML = win(V.inboxView({ list: ["promo", "ledger", "mobile"], sel: "ledger", detail: "ledger" }));
    else if (name === "inbox-dash") wrap.innerHTML = win(V.inboxView({ list: ["promo", "ledger", "mobile"], sel: "dashCI", detail: "dash" }));
    else wrap.innerHTML = T.debug(name, win);
    document.body.appendChild(wrap);
    window.scrollTo(0, 0);
  }
})();
