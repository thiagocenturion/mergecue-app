// Hero demo satellites: the small windows around the main MergeCue window, kept in step with the story it plays.
//   notes: MergeCue's macOS notifications (top left)
//   term:  the coding agent's terminal, Claude Code or Codex, calling MergeCue MCP (bottom left)
//   ci:    the change request's checks (top right)
//   pop:   the menu bar popover (right)
// Harborline sample data, as in views.js. Plain templates and small DOM helpers; timeline.js drives them.
(function () {
  "use strict";

  var V = window.MCDemoViews, I = V.I, Mk = V.Mk;

  function shell(cls, title, body, dark) {
    return '<div class="sat ' + cls + (dark ? " dark" : "") + '"><div class="sat-bar"><span class="lights"><i></i><i></i><i></i></span><b>' + title + '</b></div><div class="sat-body">' + body + "</div></div>";
  }

  // ---------- Notifications ----------
  // The icon says who is behind it (their avatar) or how it went (green check, red cross), with MergeCue's icon as the
  // badge; the title what happened; then who and where (NotificationText, NotificationArtwork, D133).
  function note(n) {
    var face = n.who ? V.P[n.who] : '<i class="nt-st ' + n.st + '">' + GLYPH[n.st] + "</i>";
    return '<div class="nt-card"><span class="nt-ic">' + face + '<img src="assets/icon-256.png" alt=""></span><div><p class="t"><b>' + n.title + "</b><span>now</span></p><p class=\"s\">" + n.sub + "</p><p>" + n.body + "</p></div></div>";
  }
  var GLYPH = {
    ok: '<svg viewBox="0 0 24 24"><path d="M6.5 12.6l3.8 3.9 7.2-8.6"/></svg>',
    bad: '<svg viewBox="0 0 24 24"><path d="M7.5 7.5l9 9M16.5 7.5l-9 9"/></svg>'
  };
  function notes() { return '<div class="sat sat-notes"><div class="nt-stack"></div></div>'; }

  // ---------- Terminal ----------
  function term() {
    return shell("sat-term", '<span class="tt">~/Code/checkout-api</span>', '<div class="tm-lines"></div><div class="tm-input"><span class="pr">&gt;</span><span class="tm-typed"></span><span class="tm-caret"></span></div><div class="tm-foot"></div>', true);
  }

  // ---------- CI ----------
  var CI = {
    promo: { prov: "gh", ref: "harborline/checkout-api #1287", jobs: [["ok", "build", "1m 12s"], ["ok", "test", "2m 40s"], ["ok", "lint", "38s"]], foot: "All checks passing" },
    ledger: { prov: "gl", ref: "harborline/ledger !214", jobs: [["ok", "build", "54s"], ["bad", "test:unit", "3m"], ["skip", "deploy:staging", "skipped"]], foot: "1 of 34 tests failed: test_jpy_payout_has_no_minor_units" },
    ledgerFixed: { prov: "gl", ref: "harborline/ledger !214", jobs: [["ok", "build", "54s"], ["bad", "test:unit", "3m"], ["ok", "worktree tests", "37 passed"]], foot: "Fix ready for review. Nothing pushed yet." },
    dash: { prov: "gh", ref: "harborline/web-dashboard #912", jobs: [["ok", "build", "1m 30s"], ["ok", "ci / unit", "2m 05s"], ["bad", "e2e (chromium)", "6m"]], foot: "1 of 42 tests failed: exports the filtered page" },
    dashFixed: { prov: "gh", ref: "harborline/web-dashboard #912", jobs: [["ok", "build", "1m 30s"], ["bad", "e2e (chromium)", "6m"], ["ok", "worktree tests", "27 passed"]], foot: "Fix ready for review. Nothing pushed yet." },
    card: { prov: "bb", ref: "harborline/mobile-app #356", jobs: [["ok", "build", "2m 18s"], ["ok", "unit tests", "86 passed"], ["ok", "ui tests", "4m 02s"]], foot: "All checks passing" }
  };
  function ciBody(k) {
    var c = CI[k];
    return '<div class="ci-h">' + Mk[c.prov] + "<b>" + c.ref + "</b></div>" + c.jobs.map(function (j) {
      var icon = j[0] === "ok" ? I.checkCircleFill : j[0] === "bad" ? I.xmarkCircleFill : I.clock;
      return '<div class="ci-row ' + j[0] + '"><span class="ci-i">' + icon + "</span><span class=\"n\">" + j[1] + '</span><span class="d">' + j[2] + "</span></div>";
    }).join("") + '<div class="ci-foot">' + c.foot + "</div>";
  }
  function ci() { return shell("sat-ci", "Checks", '<div class="ci-in"></div>'); }

  // ---------- Popover window ----------
  function pop() { return '<div class="sat sat-pop"><div class="sat-popin"></div></div>'; }

  window.MCDemoSat = { notes: notes, note: note, term: term, ci: ci, ciBody: ciBody, pop: pop };
})();
