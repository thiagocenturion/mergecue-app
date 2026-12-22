// Hero demo views, part 1: the screen, the window shell and sidebar, the inbox with its detail panels, the menu bar
// popover. HTML replicas of MergeCue's SwiftUI views at the app's point sizes, filled with the Harborline sample data
// of the marketing renders (fictional company; preview data). Plain template functions; timeline.js mounts them.
(function () {
  "use strict";

  var G = window.MCDemoIcons, I = G.I, Mk = G.Mk, av = G.avatar;
  var IMG = "demo/img/";
  var ic = function (svg, cls) { return svg.replace("<svg", '<svg class="' + cls + '"'); };

  // People of the marketing world: avatar seed = provider prefix + username (PreviewWorld.person).
  var P = {
    sofia: av("gh-sofiamarques"), tomas: av("gh-tomasherrera"), ingrid: av("gh-isolberg"), amara: av("gh-amara-ok"),
    rahul: av("gh-rverma"), aiko: av("bb-aiko.t"), joonho: av("gl-joonho.lee"), lucas: av("gl-lucas.ferreira")
  };

  // ---------- Screen: wallpaper, menu bar, window ----------

  function menubar() {
    return '<div class="d-menubar"><span class="menus"><span class="apple"></span><b>MergeCue</b><span>File</span><span>Edit</span><span>View</span><span>Window</span><span>Help</span></span>' +
      '<span class="status"><span class="d-mbicon" data-hit="mbicon"><img src="assets/menubar-icon.png" alt=""></span><span class="ctl"></span><span>Mon 21 Dec&nbsp;&nbsp;13:45</span></span></div>';
  }

  // Traffic lights, the sidebar toggle and "?" (the screen's guide), as in the app's title bar.
  function titlebar() {
    return '<div class="d-lights"><i></i><i></i><i></i></div><span class="d-tbtn side">' + I.sidebar + '</span><span class="d-tbtn help">' + I.help + "</span>";
  }

  function screen() {
    return '<div class="d-wall"></div>' + menubar() +
      '<div class="d-win"><div class="d-aurora"></div>' + titlebar() + '<div class="d-winbody"></div>' +
      '<div class="d-dim"></div><div class="d-sheetslot"></div><div class="d-bannerslot"></div><div class="d-menuslot"></div></div>' +
      '<div class="d-popslot"></div>' +
      '<div class="d-cursor"><svg viewBox="0 0 28 36"><path d="M4.5 3.2v23.6l5.9-5.6 3.9 9.1 3.9-1.7-3.9-8.9h8.2z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg></div>';
  }

  // ---------- Sidebar ----------

  function sidebar(active, counts) {
    counts = counts || {};
    var rows = [["inbox", I.tray, "Inbox", counts.inbox], ["reviews", I.reviews, "Reviews", 1], ["prs", I.pull, "Pull requests"], ["tasks", I.tasks, "Tasks", counts.tasks],
      ["rules", I.rules, "Rules"], ["settings", I.gear, "Settings"]];
    return '<div class="d-side"><div class="d-me"><span class="ring">' + P.sofia + "</span><b>Sofia Marques</b><span>@sofiamarques</span></div><div class=\"d-nav\">" +
      rows.map(function (r) {
        return '<div class="' + (r[0] === active ? "on" : "") + '" data-hit="nav-' + r[0] + '">' + r[1] + "<span>" + r[2] + "</span>" + (r[3] ? "<em>" + r[3] + "</em>" : "") + "</div>";
      }).join("") + '</div><div class="d-sidehr"></div><div class="d-acc-h">Connected accounts</div><div class="d-accs">' +
      [["gh", "GitHub", "sofiamarques"], ["gl", "GitLab", "sofia.marques"], ["bb", "Bitbucket", "sofia-marques"]].map(function (a) {
        return "<div>" + Mk[a[0]] + "<p><b>" + a[1] + "</b><span>" + a[2] + "</span></p><i></i>" + ic(I.chevR, "chev") + "</div>";
      }).join("") + '</div><span class="d-prevbadge">' + I.eyeWarn + 'Preview data</span><div class="d-synced">' + I.sync + "<span>Synced 1 min ago</span>" + ic(I.chevR, "chev") + "</div></div>";
  }

  // ---------- Inbox list ----------

  var GROUPS = {
    promo: { prov: "gh", title: "Apply promo codes before tax", repo: "harborline/checkout-api #1287", n: 1 },
    ledger: { prov: "gl", title: "Batch multi-currency payouts", repo: "harborline/ledger !214", n: 1 },
    mobile: { prov: "bb", title: "Queue receipts while offline", repo: "harborline/mobile-app #358", n: 1 },
    dash: { prov: "gh", title: "Paginate and export payouts", repo: "harborline/web-dashboard #912", n: 3, fixall: 5 }
  };
  var ITEMS = {
    promo: { kind: "Changes requested", time: "3 min ago", icon: "bang", tone: "needs", title: "Tom&aacute;s requested changes", sub: "discount.go:139",
      who: "tomas", name: "Tom&aacute;s", quote: "This discounts the tax too: Promo.Apply runs on the taxed amount, so a 20% code also takes 20% off the VAT.", btn: "Fix now", n: 1 },
    ledger: { kind: "CI failed", time: "6 min ago", icon: "xmarkFill", tone: "needs", title: "CI failed", sub: "test:unit &middot; 1 of 34 tests failed", btn: "Investigate with AI", n: 0 },
    mobile: { kind: "Re-approval needed", time: "14 min ago", icon: "reapprove", tone: "wait", title: "Re-approval needed", sub: "New commits reset your approval", btn: "Approve", n: 0 },
    dashIngrid: { kind: "Review comment", time: "22 min ago", icon: "comment", tone: "acc", title: "New comment from Ingrid", sub: "PayoutsTable.tsx:142",
      who: "ingrid", name: "Ingrid", quote: "Keep the page and search in the URL, please. Support shares links to filtered views and they all reset to page 1.", btn: "Fix now", n: 1 },
    dashCI: { kind: "CI failed", time: "24 min ago", icon: "xmarkFill", tone: "needs", title: "CI failed", sub: "ci / e2e (chromium) &middot; 1 of 42 tests failed", btn: "Investigate with AI", n: 4, read: true },
    dashAmara: { kind: "Review comment", time: "58 min ago", icon: "comment", tone: "acc", title: "New comment from Amara", sub: "exportCsv.ts:19",
      who: "amara", name: "Amara", quote: "Amounts go out as floats, so finance gets 2450.1 instead of 2450.10. Export a fixed two-decimal string from the minor units.", btn: "Fix now", n: 1 }
  };

  function groupRow(k) {
    var g = GROUPS[k];
    return '<div class="d-group" data-id="wg-' + k + '"><span class="badge b-' + g.prov + '">' + Mk[g.prov + "C"] + "</span><p><b>" + g.title + "</b><span>" + g.repo + "</span></p>" +
      '<span class="d-count">' + g.n + "</span>" + (g.fixall ? '<span class="d-btn sec sm d-fixall">' + I.rules + "Fix all (" + g.fixall + ")</span>" : "") + ic(I.open, "gi") + ic(I.chevD, "gi chev") + "</div>";
  }
  function statusIcon(it) {
    if (it.icon === "reapprove") return '<span class="si si-wait">' + I.refresh + "</span>";
    if (it.icon === "comment") return '<span class="si si-acc">' + I.bubbleFill + "</span>";
    return '<span class="si si-' + it.tone + '">' + I[it.icon] + "</span>";
  }
  function itemCard(k, sel) {
    var it = ITEMS[k];
    return '<div class="d-item' + (sel ? " sel" : "") + '" data-id="wi-' + k + '"><div class="d-meta">' + (it.read ? "" : "<i></i>") + it.kind +
      '<span class="r">' + it.time + ic(I.checkCircle, "mi") + ic(I.open, "mi") + '<span class="d-dots">' + I.dots + "</span></span></div>" +
      '<div class="d-it-body"><div class="txt"><div class="d-ttl">' + statusIcon(it) + it.title + '</div><div class="d-it-sub">' + it.sub + "</div>" +
      (it.quote ? '<div class="d-it-c">' + P[it.who] + "<p><b>" + it.name + "</b>" + it.quote + "</p></div>" : "") + "</div>" +
      '<span class="d-btn ' + (sel ? "pri" : "sec") + '" data-hit="wbtn-' + k + '">' + (sel ? I.sparkle : "") + it.btn + "</span></div>" +
      '<div class="d-it-n">' + I.bubble + it.n + "</div></div>";
  }
  var LISTS = { promo: ["promo"], ledger: ["ledger"], mobile: ["mobile"], dash: ["dashIngrid", "dashCI", "dashAmara"] };

  function inboxMain(s) {
    var list = (s.list || ["promo", "ledger", "mobile", "dash"]).map(function (g) {
      return '<div class="d-gwrap" data-g="' + g + '">' + groupRow(g) + '<div class="d-gitems">' + LISTS[g].map(function (k) { return itemCard(k, s.sel === k); }).join("") + "</div></div>";
    }).join("");
    var n = s.needs == null ? 6 : s.needs;
    return '<div class="d-main"><div class="d-hello">Good afternoon, Sofia</div><div class="d-sub"><span class="d-needs-n">' + n + "</span> items need your attention</div>" +
      '<div class="d-search' + (s.query ? " typed" : "") + '" data-hit="search">' + I.search + '<span class="d-q">' + (s.query || "Search") + "</span><kbd>&#8984;</kbd><kbd>K</kbd></div>" +
      '<div class="d-chips"><span class="d-chip on">All</span><span class="d-chip">Mine</span><span class="d-chip">Reviews</span><span class="d-filter">' + I.filter + "</span></div>" +
      '<div class="d-authors"><span>' + P.sofia + av("bb-ybenali") + "</span>All authors</div>" +
      '<div class="d-stats"><div class="d-stat"><i class="ic-needs">' + I.exclaim + '</i><p><span>Needs you</span><b class="d-sneeds">' + n + "</b></p></div>" +
      '<div class="d-stat"><i class="ic-prog">' + I.spinner + '</i><p><span>In progress</span><b class="d-sprog">' + (s.prog == null ? 1 : s.prog) + "</b></p></div>" +
      '<div class="d-stat"><i class="ic-ready">' + I.check + '</i><p><span>Ready</span><b class="d-sready">' + (s.ready == null ? 2 : s.ready) + "</b></p></div></div>" +
      '<div class="d-listclip"><div class="d-list">' + list + "</div></div></div>";
  }

  // ---------- Detail panels ----------

  function code(rows, cls) {
    return '<div class="d-lines' + (cls ? " " + cls : "") + '">' + rows.map(function (r) {
      var k = r[1] === "-" ? "del" : r[1] === "+" ? "add" : r[1] === "@" ? "hunk" : "", anchor = r[3] ? " anc" : "";
      return '<div class="' + k + anchor + '"><span>' + r[0] + "</span><span>" + (r[1] === "@" || r[1] === " " ? "" : r[1] === "-" ? "-" : "+") + "</span><span>" + r[2] + "</span></div>";
    }).join("") + "</div>";
  }
  // Header of the change request panel (ChangeRequestPanel.header): badge, repository, number, open; the status pill
  // in the row when it fits, else on its own line.
  function detailHead(o) {
    return '<div class="d-dhead"><div class="d-dh"><span class="badge b-' + o.prov + '">' + Mk[o.prov + "C"] + "</span><b>" + o.repo + '</b><span class="num">' + o.num + "</span>" +
      '<span class="ib">' + I.open + '</span><span class="sp"></span>' + (o.inlinePill ? pill(o.pill) : "") + (o.extra || "") +
      '<span class="d-circ">' + I.dots + '</span><span class="d-circ">' + I.x + "</span></div>" + (o.inlinePill ? "" : '<div class="d-dpill">' + pill(o.pill) + "</div>") +
      '<div class="d-dt">' + o.title + '</div><div class="d-dm">' + o.meta + "</div></div>" +
      '<div class="d-tabs"><span class="on"><b>Conversation</b></span><span><b>Files</b><em>' + o.files + "</em></span><span><b>Checks</b></span><span><b>Timeline</b></span></div>";
  }
  function pill(text) { return '<span class="d-spill p-needs"><i></i>' + text + "</span>"; }
  function bigButton(label) {
    return '<div class="d-bigbtn" data-hit="bigfix"><span class="lbl">' + I.sparkle + label + '</span><span class="split">' + I.chevD + "</span></div>";
  }
  var DOT = ' <i class="sep">&bull;</i> ';

  function detailPromo() {
    return detailHead({ prov: "gh", repo: "harborline/checkout-api", num: "#1287", pill: "Changes requested", title: "Apply promo codes before tax", meta: "Opened 5 h ago" + DOT + "by sofiamarques" + DOT + "2 commits", files: 3 }) +
      '<div class="d-scroll"><div class="d-code"><div class="d-codeh">' + I.doc + "<b>discount.go</b><span class=\"lr\">Lines 136&ndash;139</span><span class=\"d-sbtn\">Open in editor" + I.open + "</span></div>" +
      code([[134, " ", "    for _, shipment := range cart.Shipments {"], [135, " ", "        subtotal := shipment.Subtotal()"], [136, "-", "        total := tax.Compute(subtotal, shipment.Region)", 1],
        [136, "+", "        taxed := tax.Compute(subtotal, shipment.Region)", 1], [137, "+", "        total := taxed", 1], [138, "+", "        if cart.Promo != nil {", 1],
        [139, "+", "            total = cart.Promo.Apply(taxed)", 1], [140, "+", "        }"], [141, " ", "        q.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID})"], [142, " ", "    }"]]) +
      '</div><div class="d-cm">' + '<div class="d-cmh">' + P.tomas + '<b>Tom&aacute;s</b><span class="t">3 min ago</span><span class="sp"></span><span class="d-chip-new"><i></i>New</span><span class="d-role">Reviewer</span>' +
      '<span class="ib">' + I.open + '</span><span class="ib">' + I.copy + '</span><span class="ib dots">' + I.dots + "</span></div>" +
      "<p>This discounts the tax too: <code>Promo.Apply</code> runs on the taxed amount, so a 20% code also takes 20% off the VAT. Apply it to the line subtotal before <code>tax.Compute</code>, and round per line, not per shipment, or a 3-item split order drifts a cent from the invoice.</p></div></div>" +
      bigButton("Fix now");
  }

  function checkCard(o) {
    return '<div class="d-check"><div class="h"><span class="si si-needs">' + I.xmarkFill + "</span><b>" + o.name + '</b><span class="d-chipx p-needs">Failed</span><span class="d-chipx p-gray">Required</span>' +
      '<span class="sp"></span><span class="d-sbtn">Open log' + I.open + "</span></div>" +
      '<div class="cnt">' + o.count + '</div><div class="facts"><span>' + I.clock + "Finished " + o.ago + "</span><span>" + I.number + '<span class="mono">' + o.sha + "</span></span><span>" + I.timer + o.dur + "</span></div>" +
      '<div class="out">' + I.shield + "<b>CI output (untrusted)</b><span>" + o.bytes + " bytes total</span></div>" +
      '<div class="d-log">' + o.log.map(function (l) { return '<div class="' + (l[0] ? "bad" : "") + '">' + (l[1] || " ") + "</div>"; }).join("") + "</div></div>";
  }

  function detailLedger() {
    return detailHead({ prov: "gl", repo: "harborline/ledger", num: "!214", pill: "CI failed", inlinePill: true, title: "Batch multi-currency payouts", meta: "Opened 3 h ago" + DOT + "by sofia.marques" + DOT + "2 commits", files: 3 }) +
      '<div class="d-scroll">' + checkCard({ name: "test:unit", count: "1 of 34 tests failed", ago: "6 min ago", sha: "d93a1f6", dur: "3 min", bytes: 437,
        log: [[0, "$ pytest tests/settlement -q --tb=short"], [0, "......................F.........."], [0, "____ test_jpy_payout_has_no_minor_units ____"],
          [0, "    assert payout.to_wire()[\"amount\"] == \"125000\""], [1, "E   AssertionError: assert '125000.00' == '125000'"], [0, "E     - 125000"], [0, "E     + 125000.00"],
          [1, "tests/settlement/test_batch.py:58: AssertionError"], [1, "FAILED tests/settlement/test_batch.py::test_jpy_payout_has_no_minor_units"],
          [1, "1 failed, 33 passed in 4.21s"], [1, "ERROR: Job failed: exit code 1"]] }) + "</div>" + bigButton("Investigate with AI");
  }

  function detailDash() {
    return detailHead({ prov: "gh", repo: "harbo...board", num: "#912", pill: "CI failed", extra: '<span class="d-btn sec sm d-fixall" data-hit="fixall">' + I.rules + "Fix all (5)</span>",
      title: "Paginate and export payouts", meta: "Opened 7 h ago" + DOT + "by sofiamarques" + DOT + "2 commits", files: 4 }) +
      '<div class="d-scroll">' + checkCard({ name: "ci / e2e (chromium)", count: "1 of 42 tests failed", ago: "24 min ago", sha: "f07c2b1", dur: "6 min", bytes: 627,
        log: [[0, "Running 42 tests using 4 workers"], [1, "  &#10008;  17 [chromium] &rsaquo; payouts.spec.ts:64:5 &rsaquo; payouts &rsaquo; exports the filtered page"], [0, ""],
          [0, "  1) [chromium] &rsaquo; payouts.spec.ts:64:5 &rsaquo; payouts &rsaquo; exports the filtered page"], [0, ""], [1, "    Error: expect(received).toBe(expected)"], [0, ""],
          [0, "    Expected: \"2450.10\""], [0, "    Received: \"2450.1\""], [0, ""], [0, "      70 |     const row = await readCsvRow(download, 3);"],
          [0, "    &gt; 71 |     expect(row.amount).toBe(\"2450.10\");"], [0, "         |                        ^"], [0, ""], [1, "  1 failed"],
          [0, "    [chromium] &rsaquo; payouts.spec.ts:64:5 &rsaquo; payouts &rsaquo; exports the filtered page"], [0, "  41 passed (48.7s)"], [1, "Error: Process completed with exit code 1."]] }) +
      "</div>" + bigButton("Investigate with AI");
  }

  function inboxView(s) {
    var det = s.detail === "promo" ? detailPromo() : s.detail === "ledger" ? detailLedger() : s.detail === "dash" ? detailDash() :
      '<div class="d-empty">' + I.tray + "<b>Select an item</b><p>Pick an item to see its conversation, code context, checks and actions.</p></div>";
    return sidebar("inbox", { inbox: s.inboxCount || 6, tasks: s.tasks || 2 }) + inboxMain(s) + '<div class="d-vsep"></div><div class="d-detail">' + det + "</div>";
  }

  // ---------- Popover ----------

  var POP = {
    promo: { g: "promo", lead: "tomas", meta: "Changes requested &middot; 3m", title: "Tom&aacute;s requested changes", btn: "Fix now", tint: true },
    ledger: { g: "ledger", meta: "test:unit failed &middot; 1 of 34 tests &middot; 6m", title: "CI failed", bang: true, btn: "Investigate with AI" },
    mobile: { g: "mobile", meta: "New commits reset your approval &middot; 14m", title: "Re-approval needed", btn: "Approve" },
    wd: { g: { prov: "gh", title: "Dark mode for the settings panel", repo: "harborline/web-dashboard #918", n: 1 }, lead: "amara", meta: "Review requested &middot; now", title: "Amara requested your review", btn: "Review with AI" },
    gl2: { g: { prov: "gl", title: "Round FX before settlement", repo: "harborline/ledger !221", n: 1 }, lead: "joonho", meta: "Changes requested &middot; now", title: "Joon-ho requested changes", btn: "Fix now", tint: true },
    bb2: { g: { prov: "bb", title: "Remember last payment method", repo: "harborline/mobile-app #356", n: 1 }, lead: "aiko", meta: "Reviewer question &middot; now", title: "New review question", btn: "Draft reply" }
  };
  function popGroup(g, id) {
    g = typeof g === "string" ? GROUPS[g] : g;
    return '<div class="d-pg" data-id="g-' + id + '"><span class="badge b-' + g.prov + '">' + Mk[g.prov + "C"] + "</span><p><b>" + g.title + "</b><span>" + g.repo + "</span></p>" +
      '<span class="d-count">' + g.n + "</span>" + ic(I.open, "gi") + ic(I.chevD, "gi chev") + "</div>";
  }
  function popItem(k) {
    var it = POP[k];
    return '<div class="d-pi" data-id="i-' + k + '"><i></i>' + (it.lead ? '<span class="lead">' + P[it.lead] + "</span>" : "") + '<p><span>' + it.meta + "</span><b>" +
      (it.bang ? '<span class="si si-needs">' + I.bang + "</span>" : "") + it.title + "</b></p>" +
      '<span class="d-btn ' + (it.tint ? "tint" : "sec") + '" data-hit="pbtn-' + k + '">' + (it.tint ? I.sparkle : "") + it.btn + "</span></div>";
  }
  function popEntry(k) { return '<div class="d-pentry" data-k="' + k + '">' + popGroup(POP[k].g, k) + '<div class="d-pib">' + popItem(k) + "</div></div>"; }
  function popover(s) {
    s = s || {};
    var needs = s.needs || ["promo", "ledger", "mobile"], count = s.count || needs.length;
    return '<div class="d-pop"><div class="d-paurora"></div><div class="d-pscroll">' +
      '<div class="d-ph"><img src="assets/icon-256.png" alt=""><p><b>MergeCue</b><span><i></i>Synced 1 min ago</span></p>' +
      '<div class="d-ptop"><span class="d-ptabs"><span class="on">' + I.tray + 'Inbox <em class="d-pinbox">' + (s.inbox || count) + "</em></span><span>" + I.pull + "</span><span>" + I.reviews + "<em>1</em></span></span>" +
      '<span class="d-pbadge">' + I.eyeWarn + "Preview data</span></div></div>" +
      '<div class="d-phr"></div><div class="d-pchips"><span class="on">All</span><span>Mine</span><span>Reviews</span></div>' +
      '<div class="d-psec"><i class="needs"></i>Needs you <span class="dot">&middot;</span> <span class="cnt d-pneeds">' + count + "</span>" + I.chevD + "</div>" +
      '<div class="d-prows d-pneedrows">' + needs.map(popEntry).join("") + "</div>" +
      (count > needs.length ? '<div class="d-viewall">View all ' + count + I.arrowR + "</div>" : "") +
      '<div class="d-psec"><i class="prog"></i>In progress <span class="dot">&middot;</span> <span class="cnt">1</span>' + I.chevD + "</div>" +
      '<div class="d-prows">' + popGroup({ prov: "gl", title: "Backfill weekend FX rates", repo: "harborline/ledger !209", n: 1 }, "fx").replace('class="d-count"', 'class="d-count gray"') + "</div></div>" +
      '<div class="d-pfoot">' + I.open + '<span>Open MergeCue</span><span class="r">' + I.refresh + I.bell + "<u></u>" + I.gear + "</span></div></div>";
  }

  window.MCDemoViews = {
    I: I, P: P, Mk: Mk, ic: ic, code: code, sidebar: sidebar, titlebar: titlebar, screen: screen, inboxView: inboxView, groupRow: groupRow, itemCard: itemCard,
    popover: popover, popEntry: popEntry, popItem: popItem, POP: POP, inboxMain: inboxMain, GROUPS: GROUPS
  };
})();
