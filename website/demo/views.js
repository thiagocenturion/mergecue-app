// Hero demo views: HTML replicas of MergeCue's popover, window, task and review screens, filled with the
// Harborline sample data used by the marketing renders. Plain template functions; timeline.js mounts and drives them.
(function () {
  "use strict";

  var IMG = "demo/img/";
  var svg = function (body, extra) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"' + (extra || "") + ">" + body + "</svg>";
  };
  // SF Symbols-like glyphs.
  var I = {
    tray: svg('<path d="M3 13.5 5.5 6A2 2 0 0 1 7.4 4.6h9.2A2 2 0 0 1 18.5 6L21 13.5V18a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/><path d="M3 13.5h5l1.5 2.5h5l1.5-2.5h5"/>'),
    review: svg('<path d="M5 4h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-7l-4.5 3.5V17H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"/><path d="m8.5 10.5 2.3 2.3 4.7-4.6"/>'),
    pull: svg('<circle cx="7" cy="18" r="1.6"/><path d="M7 16.4V5M7 5 4.5 7.5M7 5l2.5 2.5M12 11l3.5 9"/>'),
    tasks: svg('<circle cx="5.5" cy="7" r="2"/><circle cx="5.5" cy="16" r="2"/><path d="M10.5 7H20M10.5 16H20"/>'),
    rules: svg('<path d="m5 19 9-9M14 10l2-2M15.5 3.5v3M14 5h3M19 9v2.5M17.8 10.2h2.5M4 6.5h2M5 5.5v2"/>'),
    gear: svg('<circle cx="12" cy="12" r="3"/><path d="M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M5.5 18.5l1.7-1.7M16.8 7.2l1.7-1.7"/>'),
    search: svg('<circle cx="10.5" cy="10.5" r="6"/><path d="m15 15 5 5"/>'),
    filter: svg('<path d="M4 7h16M7 12h10M10 17h4"/>'),
    chevD: svg('<path d="m6 9 6 6 6-6"/>'),
    chevU: svg('<path d="m6 15 6-6 6 6"/>'),
    chevR: svg('<path d="m9 6 6 6-6 6"/>'),
    chevL: svg('<path d="m15 6-6 6 6 6"/>'),
    open: svg('<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M10 14l5-5M11 9h4v4"/>'),
    dots: '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="1.8"/><circle cx="12" cy="12" r="1.8"/><circle cx="19" cy="12" r="1.8"/></svg>',
    x: svg('<path d="M6 6l12 12M18 6 6 18"/>'),
    sparkle: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2.5c.6 4.6 2.9 6.9 7.5 7.5-4.6.6-6.9 2.9-7.5 7.5-.6-4.6-2.9-6.9-7.5-7.5 4.6-.6 6.9-2.9 7.5-7.5z" transform="translate(0 2)"/></svg>',
    check: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12.5 4.5 4.5L19 7.5"/></svg>',
    checkCircle: svg('<circle cx="12" cy="12" r="9"/><path d="m8 12.3 2.8 2.8L16.2 9.6"/>'),
    bang: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="currentColor"/><path d="M12 6.8v6.4" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/><circle cx="12" cy="16.9" r="1.4" fill="#fff"/></svg>',
    xmarkFill: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="currentColor"/><path d="M8.5 8.5l7 7M15.5 8.5l-7 7" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/></svg>',
    bubble: svg('<path d="M5 5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-8l-4 3v-3H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/>'),
    doc: svg('<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z"/><path d="M14 3v5h5"/>'),
    docText: svg('<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z"/><path d="M14 3v5h5M9 13h6M9 17h6"/>'),
    plusminus: svg('<path d="M12 5v8M8 9h8M8 18h8"/>'),
    branch: svg('<path d="M6 4v4a4 4 0 0 0 4 4h4a4 4 0 0 0 4-4V4M12 12v8"/>'),
    cylinder: svg('<ellipse cx="12" cy="6" rx="7" ry="3"/><path d="M5 6v12c0 1.7 3.1 3 7 3s7-1.3 7-3V6M5 12c0 1.7 3.1 3 7 3s7-1.3 7-3"/>'),
    sync: svg('<path d="M20 12a8 8 0 0 1-14.3 4.9M4 12a8 8 0 0 1 14.3-4.9"/><path d="M18.5 3v4.2h-4.2M5.5 21v-4.2h4.2"/>'),
    refresh: svg('<path d="M19.5 12A7.5 7.5 0 1 1 15 5.1"/><path d="M15 2v3.5h3.5"/>'),
    bell: svg('<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20.5a2 2 0 0 0 4 0"/>'),
    info: svg('<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.6v.2"/>'),
    clock: svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    copy: svg('<rect x="8" y="8" width="11" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H7a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h1"/>'),
    arrowR: svg('<path d="M5 12h14M13 6l6 6-6 6"/>'),
    list: svg('<path d="M9 7h11M9 12h11M9 17h11M4.5 7h.5M4.5 12h.5M4.5 17h.5"/>'),
    flask: svg('<path d="M9 3h6M10 3v6l-5 9a2 2 0 0 0 1.8 3h10.4A2 2 0 0 0 19 18l-5-9V3"/><path d="M7.5 14h9"/>'),
    trash: svg('<path d="M4 7h16M10 7V4h4v3M6 7l1 13h10l1-13M10 11v6M14 11v6"/>'),
    share: svg('<path d="M12 15V3M8 7l4-4 4 4M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7"/>'),
    book: svg('<path d="M3 5.5C5 4.5 8 4.5 12 6c4-1.5 7-1.5 9-.5V19c-2-1-5-1-9 .5-4-1.5-7-1.5-9-.5z"/><path d="M12 6v13.5"/>'),
    reply: svg('<path d="M10 5 4 11l6 6"/><path d="M4 11h10a6 6 0 0 1 6 6v2"/>'),
    replies: svg('<path d="M4 6h11a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H9l-3.5 3v-3H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z"/><path d="M17 10h3a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-1v2.5L16 19h-3"/>'),
    progress: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1"/></svg>',
    eye: svg('<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>')
  };

  var P = { gh: IMG + "github.png", gl: IMG + "gitlab.png", bb: IMG + "bitbucket.png" };

  // ---------- Menu bar + popover ----------

  function menubar() {
    return '<div class="d-menubar"><span class="menus"><b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Go</span><span>Window</span><span>Help</span></span>' +
      '<span class="status"><span class="d-mbicon" data-hit="mbicon"><img src="assets/menubar-icon.png" alt=""></span><span>Mon 21 Dec&nbsp;&nbsp;09:15</span></span></div>';
  }

  function popGroup(g) {
    return '<div class="d-pg" data-id="g-' + g.id + '"><img src="' + P[g.prov] + '" alt=""><div><b>' + g.title + '</b><span>' + g.repo + '</span></div>' +
      '<span class="d-badge">1</span>' + I.open.replace("<svg", '<svg class="d-ico"') + I.chevD.replace("<svg", '<svg class="d-ico"') + "</div>";
  }
  function popItem(it) {
    var lead = it.avatar ? '<img src="' + it.avatar + '" alt="">' : "";
    var title = (it.bang ? '<span style="color:var(--needs)">' + I.bang + "</span>" : "") + it.title;
    var cls = it.btnClass || "sec";
    return '<div class="d-pi" data-id="i-' + it.id + '"><i></i>' + lead + '<div class="tx"><span>' + it.meta + "</span><b>" + title + "</b></div>" +
      '<span class="d-btn ' + cls + '" data-hit="pbtn-' + it.id + '">' + (cls === "tint" ? I.sparkle : "") + it.btn + "</span></div>";
  }
  function popover(s) {
    s = s || {};
    var needs = s.needs || [];
    var html = '<div class="d-pop">' +
      '<div class="d-ph"><img src="assets/icon-256.png" alt=""><div><b>MergeCue</b><span><i></i>Synced 1 min ago</span></div>' +
      '<div style="display:grid;justify-items:end"><span class="d-ptabs"><span class="on">' + I.tray + 'Inbox <em class="d-pinbox">' + (s.inbox || 6) + "</em></span><span>" + I.pull + "</span><span>" + I.review + "<em>1</em></span></span>" +
      '<span class="d-pbadge">' + I.eye.replace("<svg", '<svg style="width:12px;height:12px;vertical-align:-2px"') + " Preview data</span></div></div>" +
      '<div class="d-phr"></div><div class="d-pchips"><span class="on">All</span><span>Mine</span><span>Reviews</span></div>' +
      '<div class="d-psec"><i style="background:var(--needs)"></i>Needs you <span>&middot;</span> <span class="cnt d-pneeds">' + (s.count || needs.length) + "</span>" + I.chevD + "</div>" +
      '<div class="d-prows d-pneedrows">' + needs.map(function (n) { return popGroup(n.g) + popItem(n.i); }).join("") + "</div>" +
      ((s.count || 0) > needs.length ? '<div class="d-viewall">View all ' + s.count + " &rarr;</div>" : "");
    if (s.progress) {
      html += '<div class="d-psec"><i style="background:var(--cyan)"></i>In progress <span>&middot;</span> <span class="cnt">1</span>' + I.chevD + "</div>" +
        '<div class="d-prows">' + popGroup({ id: "fx", prov: "gl", title: "Backfill weekend FX rates", repo: "harborline/ledger !209" }) + "</div>";
    }
    html += '<div class="d-pfoot">' + I.open + 'Open MergeCue<span class="r">' + I.refresh + I.bell + '<span style="width:1px;height:22px;background:var(--line2)"></span>' + I.gear + "</span></div></div>";
    return html;
  }

  // Harborline items, shared by popover and window.
  var D = {
    promoG: { id: "promo", prov: "gh", title: "Apply promo codes before tax", repo: "harborline/checkout-api #1287" },
    promoI: { id: "promo", avatar: IMG + "tomas.png", meta: "Blocking comment &middot; 3m", title: "Tom&aacute;s requested changes", btn: "Fix now", btnClass: "tint" },
    ledgerG: { id: "ledger", prov: "gl", title: "Batch multi-currency payouts", repo: "harborline/ledger !214" },
    ledgerI: { id: "ledger", meta: "test:unit failed &middot; 1 of 34 tests &middot; 6m", title: "CI failed", bang: true, btn: "Investigate" },
    mobileG: { id: "mobile", prov: "bb", title: "Queue receipts while offline", repo: "harborline/mobile-app #358" },
    mobileI: { id: "mobile", meta: "New commits reset your approval &middot; 14m", title: "Re-approval needed", btn: "Approve" },
    dashG: { id: "dash", prov: "gh", title: "Paginate and export payouts", repo: "harborline/web-dashboard #912" },
    dashI: { id: "dash", meta: "4 review comments &middot; CI failed &middot; 7h", title: "Ingrid requested changes", btn: "Fix all (5)", btnClass: "tint" }
  };

  // ---------- Window ----------

  function sidebar(active, counts) {
    counts = counts || {};
    var rows = [["inbox", I.tray, "Inbox", counts.inbox], ["reviews", I.review, "Reviews", 1], ["prs", I.pull, "Pull requests"], ["tasks", I.tasks, "Tasks", counts.tasks],
      ["rules", I.rules, "Rules"], ["settings", I.gear, "Settings"]];
    return '<div class="d-side"><div class="d-me"><img src="' + IMG + 'sofia.png" alt=""><b>Sofia Marques</b><span>@sofiamarques</span></div><div class="d-nav">' +
      rows.map(function (r) {
        return '<div class="' + (r[0] === active ? "on" : "") + '" data-hit="nav-' + r[0] + '">' + r[1] + r[2] + (r[3] ? "<em>" + r[3] + "</em>" : "") + "</div>";
      }).join("") + '</div><div class="d-sidehr"></div><div class="d-acc-h">Connected accounts</div><div class="d-accs">' +
      [["gh", "GitHub", "sofiamarques"], ["gl", "GitLab", "sofia.marques"], ["bb", "Bitbucket", "sofia-marques"]].map(function (a) {
        return '<div><img src="' + P[a[0]] + '" alt=""><div><b>' + a[1] + "</b><span>" + a[2] + "</span></div><i></i>" + I.chevR + "</div>";
      }).join("") + '</div><span class="d-prevbadge">' + I.eye.replace("<svg", '<svg style="width:12px;height:12px;vertical-align:-2px"') + ' Preview data</span><div class="d-synced">' + I.sync + 'Synced 1 min ago<span style="margin-left:auto">' + I.chevR.replace("<svg", '<svg style="width:14px;height:14px"') + "</span></div></div>";
  }

  function winGroup(g) {
    return '<div class="d-group" data-id="wg-' + g.id + '"><img src="' + P[g.prov] + '" alt=""><div><b>' + g.title + "</b><span>" + g.repo + '</span></div><span class="d-badge">1</span>' +
      I.open.replace("<svg", '<svg class="d-ico"') + I.chevD.replace("<svg", '<svg class="d-ico"') + "</div>";
  }
  function winItem(o) {
    return '<div class="d-item' + (o.sel ? " sel" : "") + '" data-id="wi-' + o.id + '"><div class="d-meta"><i></i>' + o.kind + '<span class="r">' + o.time + I.checkCircle + I.open + '<span class="d-dots">' + I.dots + "</span></span></div>" +
      '<div class="d-it-body"><div><div class="d-ttl"><span style="color:var(--needs)">' + (o.x ? I.xmarkFill : I.bang) + "</span>" + o.title + '</div><div class="d-it-sub">' + o.sub + "</div>" +
      (o.comment ? '<div class="d-it-c"><img src="' + IMG + 'tomas.png" alt=""><b>Tom&aacute;s</b><span>' + o.comment + "</span></div>" : "") + "</div>" +
      '<span class="d-btn ' + (o.pri ? "pri" : "sec") + '" data-hit="wbtn-' + o.id + '">' + (o.pri ? I.sparkle : "") + o.btn + "</span></div>" +
      '<div class="d-it-n">' + I.bubble + (o.n || 0) + "</div></div>";
  }
  var W = {
    promo: { id: "promo", kind: "Changes requested", time: "3 min ago", title: "Tom&aacute;s requested changes", sub: "discount.go:139", comment: "This discounts the tax too: Promo.Apply runs on the taxed amount, so a 20% code also takes...", btn: "Fix now", pri: true, n: 1 },
    ledger: { id: "ledger", kind: "CI failed", time: "6 min ago", title: "CI failed", x: true, sub: "test:unit &middot; 1 of 34 tests failed", btn: "Investigate" },
    mobile: { id: "mobile", kind: "Re-approval needed", time: "14 min ago", title: "Re-approval needed", sub: "New commits reset your approval", btn: "Approve" },
    dash: { id: "dash", kind: "Changes requested", time: "7 h ago", title: "Ingrid requested changes", sub: "4 review comments, 1 CI failure", btn: "Fix all (5)", pri: true, n: 5 }
  };

  function inboxMain(s) {
    var list = (s.list || []).map(function (k) {
      var g = { promo: D.promoG, ledger: D.ledgerG, mobile: D.mobileG, dash: D.dashG }[k];
      var it = Object.assign({}, W[k], { sel: s.sel === k });
      return winGroup(g) + winItem(it);
    }).join("");
    return '<div class="d-main"><div class="d-hello">Good afternoon, Sofia</div><div class="d-sub">' + (s.needs || 6) + ' items need your attention</div>' +
      '<div class="d-search">' + I.search + "Search<kbd>&#8984; K</kbd></div>" +
      '<div class="d-chips"><span class="d-chip on">All</span><span class="d-chip">Mine</span><span class="d-chip">Reviews</span><span class="d-filter">' + I.filter + "</span></div>" +
      '<div class="d-authors"><span><img src="' + IMG + 'sofia.png" alt=""><img src="' + IMG + 'tomas.png" alt=""></span>All authors</div>' +
      '<div class="d-stats"><div class="d-stat"><i class="ic-needs">' + I.bang.replace('fill="currentColor"', 'fill="none"').replace('stroke="#fff"', 'stroke="currentColor"').replace('fill="#fff"', 'fill="currentColor"') + '</i><div><span>Needs you</span><b class="d-sneeds">' + (s.needs || 6) + "</b></div></div>" +
      '<div class="d-stat"><i class="ic-prog">' + I.progress + '</i><div><span>In progress</span><b class="d-sprog">' + (s.prog || 1) + "</b></div></div>" +
      '<div class="d-stat"><i class="ic-ready">' + I.check + '</i><div><span>Ready</span><b class="d-sready">' + (s.ready || 2) + "</b></div></div></div>" +
      '<div class="d-list">' + list + "</div></div>";
  }

  function codeLines(rows) {
    return rows.map(function (r) {
      return '<div class="' + (r[1] === "-" ? "del" : r[1] === "+" ? "add" : r[1] === "@" ? "hunk" : "") + '"><span>' + r[0] + "</span><span>" + (r[1] === "@" ? "" : r[1].trim()) + "</span><span>" + r[2] + "</span></div>";
    }).join("");
  }

  function detailPromo() {
    return '<div class="d-dh"><img src="' + P.gh + '" alt=""><b>harborline/checkout-api</b><span>#1287</span>' + I.open.replace("<svg", '<svg class="d-ico"') +
      '<span class="r"><span class="d-circ">' + I.dots + '</span><span class="d-circ">' + I.x + "</span></span></div>" +
      '<div style="margin:14px 0 0 4px"><span class="d-pill p-needs"><i></i>Changes requested</span></div>' +
      '<div class="d-dt">Apply promo codes before tax</div><div class="d-dm">Opened 5 h ago &nbsp;&bull;&nbsp; by sofiamarques &nbsp;&bull;&nbsp; 2 commits</div>' +
      '<div class="d-tabs"><span class="on">Conversation</span><span>Files <em>3</em></span><span>Checks</span><span>Timeline</span></div>' +
      '<div class="d-code"><div class="d-codeh">' + I.doc + 'discount.go<span class="r">Lines 136&ndash;139<b>Open in editor</b></span></div><div class="d-lines">' +
      codeLines([[134, " ", "    for _, shipment := range cart.Shipments {"], [135, " ", "        subtotal := shipment.Subtotal()"], [136, "-", "        total := tax.Compute(subtotal, shipment.Region"],
        [136, "+", "        taxed := tax.Compute(subtotal, shipment.Region"], [137, "+", "        total := taxed"], [138, "+", "        if cart.Promo != nil {"],
        [139, "+", "            total = cart.Promo.Apply(taxed)"], [140, "+", "        }"], [141, " ", "        q.Shipments = append(q.Shipments, ShipmentQuot"], [142, " ", "    }"]]) +
      "</div></div>" +
      '<div class="d-cm"><img src="' + IMG + 'tomas.png" alt=""><div class="d-cmh"><b>Tom&aacute;s</b><span>3 min ago</span><span class="d-pill p-new" style="margin-left:auto"><i></i>New</span><span class="d-pill p-gray">Reviewer</span>' +
      '<span class="r">' + I.open + I.copy + I.dots + "</span></div>" +
      "<p>This discounts the tax too: <code>Promo.Apply</code> runs on the taxed amount, so a 20% code also takes 20% off the VAT. Apply it to the line subtotal before <code>tax.Compute</code>, and round per line, not per shipment, or a 3-item split order drifts a cent from the invoice.</p></div>" +
      '<div class="d-bigbtn" data-hit="bigfix">' + I.sparkle + 'Fix now<span class="split">' + I.chevD + "</span></div>";
  }

  function detailLedger() {
    return '<div class="d-dh"><img src="' + P.gl + '" alt=""><b>harborline/ledger</b><span>!214</span>' + I.open.replace("<svg", '<svg class="d-ico"') +
      '<span class="r"><span class="d-circ">' + I.dots + '</span><span class="d-circ">' + I.x + "</span></span></div>" +
      '<div style="margin:14px 0 0 4px"><span class="d-pill p-needs"><i></i>CI failed</span></div>' +
      '<div class="d-dt">Batch multi-currency payouts</div><div class="d-dm">Opened 3 h ago &nbsp;&bull;&nbsp; by sofia.marques &nbsp;&bull;&nbsp; 2 commits</div>' +
      '<div class="d-tabs"><span class="on">Conversation</span><span>Files <em>3</em></span><span>Checks</span><span>Timeline</span></div>' +
      '<div class="d-code"><div class="d-codeh"><span style="color:var(--needs);display:flex">' + I.xmarkFill + '</span>test:unit<span class="d-pill p-needs" style="height:20px;font-size:12px">Failed</span><span class="r"><b>Open log</b></span></div>' +
      '<div style="padding:8px 16px;color:var(--t2);font-size:13px">1 of 34 tests failed &middot; Finished 8 min ago &middot; 3 min</div><div class="d-lines" style="font-size:11.5px;line-height:19px">' +
      codeLines([["", " ", "$ pytest tests/settlement -q --tb=short"], ["", " ", "...................F.............."], ["", "-", "FAILED tests/settlement/test_batch.py::test_jpy_payout"],
        ["", "-", "E   assert payout.to_minor() == 125000"], ["", "-", "E   +  where 125000.0 = ..."], ["", " ", "1 failed, 33 passed in 4.21s"], ["", "-", "ERROR: Job failed: exit code 1"]]) +
      "</div></div>" +
      '<div class="d-bigbtn" data-hit="bigfix">' + I.sparkle + 'Investigate with AI<span class="split">' + I.chevD + "</span></div>";
  }

  function detailDash() {
    return '<div class="d-dh"><img src="' + P.gh + '" alt=""><b>harbo...board</b><span>#912</span>' + I.open.replace("<svg", '<svg class="d-ico"') +
      '<span class="d-btn sec" data-hit="fixall" style="height:30px;font-size:13.5px;padding:0 12px;margin-left:10px">' + I.sparkle + 'Fix all (5)</span>' +
      '<span class="r"><span class="d-circ">' + I.dots + '</span><span class="d-circ">' + I.x + "</span></span></div>" +
      '<div style="margin:14px 0 0 4px"><span class="d-pill p-needs"><i></i>Changes requested</span></div>' +
      '<div class="d-dt">Paginate and export payouts</div><div class="d-dm">Opened 7 h ago &nbsp;&bull;&nbsp; by sofiamarques &nbsp;&bull;&nbsp; 4 commits</div>' +
      '<div class="d-tabs"><span class="on">Conversation</span><span>Files <em>4</em></span><span>Checks</span><span>Timeline</span></div>' +
      ["Ingrid|PayoutsTable.tsx:87|<code>pageSize</code> comes straight from the query string. Clamp it (max 200) or anyone can ask for 50k rows in one call.",
        "Rahul|usePayouts.ts:34|This refetches on every keystroke in the search box. Debounce it, 300 ms like the other tables.",
        "Amara|exportCsv.ts:19|Amounts go out as floats, so finance gets 2450.1 instead of 2450.10."].map(function (c) {
        var p = c.split("|");
        return '<div class="d-cm" style="border-color:var(--line);border-width:1px;padding:12px 16px"><span class="d-circ" style="width:34px;height:34px;font-weight:600">' + p[0][0] + '</span><div class="d-cmh"><b>' + p[0] + "</b><span>" + p[1] + "</span></div><p style=\"font-size:13.5px\">" + p[2] + "</p></div>";
      }).join("");
  }

  function inboxView(s) {
    var det = s.detail === "promo" ? detailPromo() : s.detail === "ledger" ? detailLedger() : s.detail === "dash" ? detailDash() :
      '<div class="d-empty">' + '<span style="width:40px;height:40px;margin:0 auto 10px;color:var(--t2)">' + I.tray + "</span><b>Select an item</b>Pick an item to see its conversation, code context, checks and actions.</div>";
    return sidebar("inbox", { inbox: s.needs || 6, tasks: s.tasks || 2 }) + inboxMain(s) + '<div class="d-detail">' + det + "</div>";
  }

  // ---------- Task (handoff / working) ----------

  function taskHeader(o) {
    return '<div class="d-back">' + I.chevL + '</div><div class="d-th"><h3>' + o.title + '</h3><span class="d-tstatus">' + taskPill(o.status || "wait") + "</span>" + I.chevD.replace("<svg", '<svg style="width:16px;height:16px;color:var(--t2)"') +
      '<span class="r"><span class="d-circ">' + I.dots + "</span></span></div>" +
      '<div class="d-tm"><img src="' + P[o.prov] + '" alt="">' + o.provName + " &middot; " + o.repo + ' <u>' + o.num + '</u><span class="sep"></span>' + I.doc + o.file + ' &middot; <span class="mono">' + o.taskId + "</span></div>";
  }
  function taskPill(st) {
    if (st === "prog") return '<span class="d-pill p-prog tick">' + I.sparkle + "In progress</span>";
    if (st === "ready") return '<span class="d-pill p-ready tick">' + I.checkCircle + "Ready</span>";
    return '<span class="d-pill p-wait">' + I.clock + "Waiting for agent</span>";
  }
  function contextCard(o) {
    return '<div class="d-tl"><h4>' + (o.ci ? "CI failure" : "Review comment") + '</h4><div class="d-cmt">' +
      (o.ci ? '<div class="h"><img src="' + P.gl + '" alt=""><b>CI log</b></div><p class="mono" style="font-size:12px;line-height:1.5;margin-left:0">$ pytest tests/settlement -q --tb=short<br>FAILED test_batch.py::test_jpy_payout<br>E   assert payout.to_minor() == 125000<br>E   +  where 125000.0 = ...<br>1 failed, 33 passed in 4.21s</p>'
        : '<div class="h"><img src="' + IMG + 'tomas.png" alt=""><b>Tom&aacute;s</b><span>3 min ago</span></div><p>This discounts the tax too: <code>Promo.Apply</code> runs on the taxed amount, so a 20% code also takes 20% off the VAT. Apply it to the line subtotal before <code>tax.Compute</code>, and round per line, not per shipment, or a 3-item split order drifts a cent from the invoice.</p>') +
      '</div><div class="d-ctx"><h4>Context ready</h4>' +
      [[I.bubble, o.ci ? "CI log excerpt" : "Review thread", o.ci ? "Bounded, redacted excerpt captured" : "1 comment from Tom&aacute;s"], [I.plusminus, "Relevant diff", o.ci ? "3 files, 151 changes" : "3 files, 89 changes"],
        [I.branch, "CI checks", o.ci ? "1 failing check" : "All checks passing"], [I.cylinder, "Mapped local repository", o.ci ? "ledger (main)" : "checkout-api (main)"],
        [I.docText, "Project instructions", "CLAUDE.md, AGENTS.md in the checkout"]].map(function (r, i) {
        return '<div class="row"><span class="ico">' + r[0] + "</span><div><b>" + r[1] + "</b><span>" + r[2] + '</span></div><span class="d-ok">' + I.check + "</span></div>";
      }).join("") + "</div></div>";
  }
  function stepper(stage) {
    var labels = ["Task created", "Waiting for agent", "In progress", "Ready for review"];
    var pct = [0, 25, 50, 75][stage] || 0;
    return '<div class="d-stepper"><span class="fill" style="width:' + pct + '%"></span>' + labels.map(function (l, i) {
      var cls = i < stage ? "done" : i === stage ? "cur" + (stage === 2 ? " vio" : stage === 3 ? " rdy" : "") : "";
      return '<div class="' + cls + '"><i>' + (i < stage ? I.check : "") + "</i>" + l + "</div>";
    }).join("") + "</div>";
  }
  function handoffCard(o) {
    var agent = o.agent || "claude";
    return '<div class="d-tr d-handoff"><div class="hd"><span class="d-step1">1</span><div><b>Open in your coding agent</b><p>MergeCue has prepared the context for your agent to work on this task.</p></div>' + I.chevU.replace("<svg", '<svg style="width:18px;height:18px;color:var(--t2)"') + "</div>" +
      '<div class="tabs2"><span class="on">With MCP</span><span>Without MCP</span></div>' +
      '<div class="d-agents"><div class="' + (agent === "claude" ? "on" : "") + '" data-hit="ag-claude"><img src="' + IMG + 'claude.png" alt="">Claude Code</div><div class="' + (agent === "codex" ? "on" : "") + '" data-hit="ag-codex"><img src="' + IMG + 'codex.png" alt="">Codex</div></div>' +
      '<div class="d-cmdl">Command</div><span class="d-tpl">' + I.list + "MergeCue default" + I.chevD + "</span>" +
      '<div class="d-cmd"><span class="d-cmdtext"></span><span class="caret"></span>' + I.copy + "</div>" +
      '<div class="d-link">Add custom instructions</div>' +
      '<div class="d-btnrow"><span class="d-btn pri d-split" data-hit="openagent">' + (agent === "claude" ? '<img src="' + IMG + 'claude.png" alt="" style="width:18px;height:18px;filter:brightness(0) invert(1)">Open in Claude Code' : '<img src="' + IMG + 'codex.png" alt="" style="width:18px;height:18px;filter:brightness(0) invert(1)">Open in Codex') +
      I.arrowR + '<span class="s">' + I.chevD + '</span></span><span class="d-btn sec">' + I.copy + "Copy command</span></div>" + stepper(1) +
      '<div class="d-note">' + I.info + "Status changes only after your agent connects.</div></div>";
  }
  function workingCard(o) {
    return '<div class="d-tr d-working"><div class="hd"><span class="ring">' + I.sparkle + '</span><div><b>' + o.agentName + ' is working</b><p>Claimed just now &middot; last heartbeat just now &middot; lease until 13:55 &middot; run_8d41c2</p></div><span class="d-cancel">Cancel task</span></div>' +
      '<div class="d-run"><span class="d-pill p-prog d-runpill">Investigating</span><span class="d-runtext">Reading the review thread and diff</span><span class="r">just now</span></div>' +
      '<div class="d-phases">' + ["Investigating", "Planning", "Editing", "Testing", "Finalizing"].map(function (p, i) { return '<div data-ph="' + i + '">' + p + "</div>"; }).join("") + "</div>" +
      '<div class="d-chg">Changes reported so far<div class="d-chgfiles">None yet</div></div><div class="d-act">' + I.chevR.replace("<svg", '<svg style="width:12px;height:12px"') + ' Activity &middot; <span class="d-actn">1</span></div>' +
      stepper(2) + '<div class="d-note">' + I.info + "Updates come from your agent through MergeCue MCP. A missed heartbeat marks the task stale, never done.</div></div>";
  }
  function readyCard(o) {
    return '<div class="d-tr"><div class="hd"><span class="ring" style="color:var(--mint);display:grid;place-items:center;width:44px;height:44px;border-radius:50%;background:color-mix(in srgb,var(--mint) 14%,transparent)">' + I.check.replace("<svg", '<svg style="width:20px;height:20px"') + '</span><div><b>Patch ready for review</b><p>' + o.agentName + ' finished 2 min ago &middot; ' + o.tests + ' tests passed in the task worktree</p></div><span class="d-btn pri" data-hit="reviewpatch" style="height:36px">Review patch' + I.arrowR + "</span></div>" +
      '<div class="d-phases" style="margin-top:26px">' + ["Investigating", "Planning", "Editing", "Testing", "Finalizing"].map(function (p) { return '<div class="on">' + p + "</div>"; }).join("") + "</div>" +
      '<div class="d-chg">Changes reported<div>' + o.files + '</div></div><div class="d-act">' + I.chevR.replace("<svg", '<svg style="width:12px;height:12px"') + " Activity &middot; 8</div>" + stepper(3) +
      '<div class="d-note">' + I.info + "Nothing is pushed or posted without your approval.</div></div>";
  }
  function taskView(o) {
    return sidebar("tasks", { inbox: 5, tasks: 2 }) + '<div class="d-task">' + taskHeader(o) + contextCard(o) + '<div class="d-tslot">' + handoffCard(o) + "</div></div>";
  }

  // ---------- Result review ----------

  function resultView(o) {
    o = o || {};
    return '<div class="d-rside"><div class="brand"><img src="assets/icon-256.png" alt="">MergeCue</div><hr><div class="d-tline">' +
      [["Tom&aacute;s requested a change", "3 min ago"], ["Claude Code started", "3 min ago"], ["Patch prepared", "1 min ago"], ["Tests finished", "just now"]].map(function (r) {
        return "<div><i>" + I.check + "</i><div><b>" + r[0] + "</b><span>" + r[1] + "</span></div></div>";
      }).join("") + '<div class="cur"><i>' + I.refresh + '</i><div><b>Waiting for your review</b><span>Ready now</span></div></div></div></div>' +
      '<div class="d-rmain"><div class="d-rh"><span class="d-back">' + I.chevL + '</span><h3>Patch ready for review</h3><span class="d-pill p-ready" style="height:28px;font-size:15px">' + I.checkCircle + "Ready</span>" + I.chevD.replace("<svg", '<svg style="width:16px;height:16px;color:var(--t2)"') +
      '<span style="margin-left:auto;display:flex;gap:16px;align-items:center"><span style="width:22px;height:22px;color:var(--t2)">' + I.book + '</span><span class="d-circ" style="width:42px;height:42px">' + I.dots + "</span></span></div>" +
      '<div class="d-rm">GitHub &middot; harborline/checkout-api #1287 &middot; Tom&aacute;s\'s requested change</div>' +
      '<div class="d-rcard"><span class="d-segs"><span class="on">Changes</span><span>Tests</span><span>Reply</span></span><span class="tot"><span class="plus">+24</span> <span class="minus">&minus;6</span> &middot; 2 files</span>' +
      '<div class="d-files"><div class="on">' + I.doc + 'discount.go<span class="n"><span class="plus">+6</span> &nbsp;<span class="minus">&minus;6</span></span></div><div>' + I.doc + 'discount_test.go<span class="n"><span class="plus">+18</span> &nbsp;<span class="minus">&minus;0</span></span></div></div>' +
      '<div class="d-code"><div class="d-codeh">' + I.doc + 'internal/pricing/discount.go<span class="r">' + I.dots.replace("<svg", '<svg style="width:16px;height:16px"') + '</span></div><div class="d-lines">' +
      codeLines([["", "@", "@@ -134,9 +134,9 @@ func (p *Pricer) Quote(ctx context.Context, cart Cart)"], [134, " ", "    for _, shipment := range cart.Shipments {"],
        [135, "-", "        subtotal := shipment.Subtotal()"], [136, "-", "        taxed := tax.Compute(subtotal, shipment.Region)"], [137, "-", "        total := taxed"],
        [138, "-", "        if cart.Promo != nil {"], [139, "-", "            total = cart.Promo.Apply(taxed)"], [140, "-", "        }"],
        [135, "+", "        // Discount each line before tax; round per line."], [136, "+", "        var subtotal money.Amount"], [137, "+", "        for _, line := range shipment.Lines {"],
        [138, "+", "            subtotal = subtotal.Add(cart.Promo.ApplyLine(line).RoundHalfEven())"], [139, "+", "        }"], [140, "+", "        total := tax.Compute(subtotal, shipment.Region)"],
        [141, " ", "        q.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID"], [142, " ", "    }"]]) + "</div></div></div>" +
      '<div class="d-rright"><div class="d-rbox"><div class="h">' + I.docText + 'What changed</div><ul><li>Moved the promo ahead of tax.Compute and round each line half-even, so VAT is charged on the discounted subtotal and split shipments match the invoice to the cent.</li>' +
      '<li class="risk">Risk: Quotes cached before the deploy keep their old totals until they expire (15 min).</li></ul><small>Summary reported by Claude Code</small></div>' +
      '<div class="d-rbox"><div class="h">' + I.flask + 'Tests<span class="d-pill p-ready"><i></i>63 passed</span></div><p><span class="mono" style="font-size:12.5px">go test ./internal/pricing/...</span> passed in the task worktree (reported by the agent). Review the changes, then apply the patch to your local branch.</p></div>' +
      '<div class="d-rbox"><div class="h">' + I.bubble + 'Proposed reply</div><div class="q">Good catch. The promo now applies per line before `tax.Compute`, rounded half-even, so VAT is charged on the discounted subtotal. Added a split-shipment test (3 lines, 2 shipments) and a per-line rounding test.</div></div></div></div>' +
      '<div class="d-rbar"><span class="d-btn pri" data-hit="apply">' + I.checkCircle + '<span class="d-applytx">Apply reviewed patch</span></span><span class="disc">' + I.trash + 'Discard</span><span class="nt">Nothing is pushed or posted without your approval.</span>' +
      '<span class="pub"><b class="d-pub" data-hit="publish">' + I.share + "Publish changes</b><span>Applies patch first. Publishing comes next.</span></span></div>";
  }

  // ---------- Sheets and toast ----------

  function replySheet() {
    return '<div class="d-sheet d-replysheet"><div class="h"><i>' + I.reply + '</i><div><b>Post reply on harborline/checkout-api #1287</b><span>GitHub &middot; sofiamarques &middot; thread &middot; internal/pricing/discount.go:139</span></div></div>' +
      '<div class="q">Good catch. The promo now applies per line before tax.Compute, rounded half-even, so VAT is charged on the discounted subtotal. Added a split-shipment test (3 lines, 2 shipments) and a per-line rounding test.</div>' +
      '<div class="inf"><span>' + I.info.replace("<svg", '<svg style="width:13px;height:13px;vertical-align:-2px"') + " MergeCue re-checks the thread and head right before posting.</span><span>" + I.info.replace("<svg", '<svg style="width:13px;height:13px;vertical-align:-2px"') + " Preview data: approving records your decision, but nothing is written or posted.</span></div>" +
      '<div class="ft"><span class="fp">Fingerprint 7c41e09b2d&hellip;</span><span class="d-btn sec">Decline</span><span class="d-btn sec">Cancel</span><span class="d-btn pri" data-hit="postreply">Approve Post reply</span></div></div>';
  }
  function fixallSheet() {
    var reps = [["PayoutsTable.tsx:87", "Ingrid", "pageSize comes straight from the query string. Clamp it (max 200).", "Clamped pageSize to 200 on the server and in the hook."],
      ["usePayouts.ts:34", "Rahul", "This refetches on every keystroke in the search box. Debounce it, 300 ms.", "Search now goes through the shared useDebouncedValue hook at 300 ms."],
      ["exportCsv.ts:19", "Amara", "Amounts go out as floats, so finance gets 2450.1 instead of 2450.10.", "Amounts are now exported as fixed two-decimal strings."]];
    return '<div class="d-sheet d-fixsheet" style="top:70px;width:720px"><div class="h"><i>' + I.replies + '</i><div><b>Approve replies on harborline/web-dashboard#912</b><span>Only checked replies are posted, one at a time. MergeCue re-reads the head and each thread right before posting and stops if anything moved.</span></div></div>' +
      reps.map(function (r, i) {
        return '<div class="d-rep"><div class="t"><span class="d-chk" data-chk="' + i + '">' + I.check + "</span><b>" + r[0] + "</b><span>&middot; " + r[1] + '</span><span class="d-pill p-ready">' + I.check.replace("<svg", '<svg style="width:11px;height:11px"') + 'Addressed</span></div><div class="c">' + r[2] + '</div><div class="a">' + r[3] + "</div></div>";
      }).join("") +
      '<div class="ft"><span class="muted"><span class="d-chkn">0</span> of 4 replies checked</span><span class="d-btn sec">Cancel</span><span class="d-btn pri" data-hit="postall">Post 4 replies</span></div></div>';
  }
  function toast(text) {
    return '<div class="d-toast"><i>' + I.check + "</i>" + text + "</div>";
  }

  // ---------- Screen ----------

  function screen() {
    return '<div class="d-wall"></div>' + menubar() + '<div class="d-win"><div class="d-lights"><i></i><i></i><i></i></div><div class="d-winbody"></div>' +
      '<div class="d-dim"></div><div class="d-sheetslot"></div><div class="d-toastslot"></div></div><div class="d-popslot"></div>' +
      '<div class="d-cursor"><svg viewBox="0 0 26 34"><path d="M3 2.5v24.2l6.3-6.1 4.2 9.6 4.1-1.8-4.1-9.3H22z" fill="#111" stroke="#fff" stroke-width="2" stroke-linejoin="round"/></svg></div>';
  }

  window.MCDemoViews = {
    I: I, D: D, W: W, screen: screen, popover: popover, popGroup: popGroup, popItem: popItem, inboxView: inboxView, winGroup: winGroup, winItem: winItem,
    taskView: taskView, handoffCard: handoffCard, workingCard: workingCard, readyCard: readyCard, taskPill: taskPill, stepper: stepper,
    resultView: resultView, replySheet: replySheet, fixallSheet: fixallSheet, toast: toast
  };
})();
