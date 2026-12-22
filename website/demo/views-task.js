// Hero demo views, part 2: the task screen (handoff, working, done), the patch review screen, the approval sheets,
// the success banner and the Publish menu. Same rules as views.js: HTML replicas of the SwiftUI views, Harborline
// sample data from the app's marketing renders (fictional; preview data).
(function () {
  "use strict";

  var V = window.MCDemoViews, I = V.I, Mk = V.Mk, P = V.P, ic = V.ic, code = V.code;
  var IMG = "demo/img/";
  var DOT = '<i class="sep">&middot;</i>';

  // ---------- Stories (data from the marketing scenes) ----------
  var S = {
    promo: {
      title: "Address Tom&aacute;s's review", prov: "gh", provName: "GitHub", repo: "harborline/checkout-api", num: "#1287", file: "discount.go:139", fileIcon: "doc", id: "mc_pr0m07",
      agent: "claude", agentName: "Claude Code", counts: { inbox: 5, tasks: 2 },
      comment: { who: "tomas", name: "Tom&aacute;s", ago: "3 min ago", html: "This discounts the tax too: <code>Promo.Apply</code> runs on the taxed amount, so a 20% code also takes 20% off the VAT. Apply it to the line subtotal before <code>tax.Compute</code>, and round per line, not per shipment, or a 3-item split order drifts a cent from the invoice." },
      ctx: [["bubble", "Review thread", "1 comment from Tom&aacute;s"], ["plusminus", "Relevant diff", "3 files, 89 changes"], ["branch", "CI checks", "All checks passing"],
        ["cylinder", "Mapped local repository", "checkout-api (main)"], ["docText", "Project instructions", "CLAUDE.md, AGENTS.md in the checkout (your agent reads it)"]],
      claimed: "Claimed 2 min ago", run: "run_8d41c2",
      phases: [["Investigating", "Reading the review thread and the diff"], ["Planning", "Planning the change in discount.go"], ["Editing", "Editing internal/pricing/discount.go"],
        ["Testing", "Testing: go test ./internal/pricing/..."], ["Finalizing", "Writing the summary and the proposed reply"]],
      files: ["internal/pricing/discount.go", "internal/pricing/discount_test.go"],
      done: "Moved the promo ahead of tax.Compute and round each line half-even, so VAT is charged on the discounted subtotal and split shipments match the invoice to the cent.",
      review: {
        sub: "GitHub " + DOT + " harborline/checkout-api #1287 " + DOT + " Tom&aacute;s's requested change",
        timeline: [["Tom&aacute;s requested a change", "3 min ago"], ["Claude Code started", "3 min ago"], ["Patch prepared", "1 min ago"], ["Tests finished", "just now"]], waiting: "Ready now",
        totals: ["+24", "&minus;6", "2 files"], files: [["discount.go", "+6", "&minus;6"], ["discount_test.go", "+18", "&minus;0"]], path: "internal/pricing/discount.go",
        diff: [["", "@", "@@ -134,9 +134,9 @@ func (p *Pricer) Quote(ctx context.Context, cart Cart) (Quote, error) {"], [134, " ", "    for _, shipment := range cart.Shipments {"],
          [135, "-", "        subtotal := shipment.Subtotal()"], [136, "-", "        taxed := tax.Compute(subtotal, shipment.Region)"], [137, "-", "        total := taxed"],
          [138, "-", "        if cart.Promo != nil {"], [139, "-", "            total = cart.Promo.Apply(taxed)"], [140, "-", "        }"],
          [135, "+", "        // Discount each line before tax; round per line."], [136, "+", "        var subtotal money.Amount"], [137, "+", "        for _, line := range shipment.Lines {"],
          [138, "+", "            subtotal = subtotal.Add(cart.Promo.ApplyLine(line).RoundHalfEven())"], [139, "+", "        }"], [140, "+", "        total := tax.Compute(subtotal, shipment.Region)"],
          [141, " ", "        q.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID, Total: total})"], [142, " ", "    }"]],
        changed: ["Moved the promo ahead of tax.Compute and round each line half-even, so VAT is charged on the discounted subtotal and split shipments match the invoice to the cent."],
        risk: "Risk: Quotes cached before the deploy keep their old totals until they expire (15 min).", agent: "Claude Code",
        tests: ["63 passed", "`go test ./internal/pricing/...` passed in the task worktree (reported by the agent). Review the changes, then apply the patch to your local branch."],
        reply: "Good catch. The promo now applies per line before `tax.Compute`, rounded half-even, so VAT is charged on the discounted subtotal. Added a split-shipment test (3 lines, 2 shipments) and a per-line rounding test.",
        head: "Current PR head matches"
      },
      sheet: { title: "Post reply on harborline/checkout-api #1287", target: "GitHub &middot; sofiamarques &middot; thread &middot; internal/pricing/discount.go:139",
        body: "Good catch. The promo now applies per line before `tax.Compute`, rounded half-even, so VAT is charged on the discounted subtotal. Added a split-shipment test (3 lines, 2 shipments) and a per-line rounding test." },
      applied: "Patch applied to ~/Code/checkout-api.", posted: "Reply posted to @tomasherrera on harborline/checkout-api #1287."
    },
    ledger: {
      title: "Investigate test:unit", prov: "gl", provName: "GitLab", repo: "harborline/ledger", num: "!214", file: "test:unit", fileIcon: "xOctagon", id: "mc_c1jpy4",
      agent: "codex", agentName: "Codex CLI", counts: { inbox: 5, tasks: 2 },
      log: ["$ pytest tests/settlement -q --tb=short", "......................F..........", "____ test_jpy_payout_has_no_minor_units ____", "    assert payout.to_wire()[\"amount\"] == \"125000\"",
        "E   AssertionError: assert '125000.00' == '125000'", "E     - 125000", "E     + 125000.00", "tests/settlement/test_batch.py:58: AssertionError&hellip;"],
      ctx: [["docSearch", "CI log excerpt", "Bounded, redacted excerpt captured"], ["plusminus", "Relevant diff", "3 files, 151 changes"], ["branch", "CI checks", "1 failing check", "warn"],
        ["cylinder", "Mapped local repository", "ledger (main)"], ["docText", "Project instructions", "AGENTS.md in the checkout (your agent reads it)"]],
      claimed: "Claimed 3 min ago", run: "run_3fa09e",
      phases: [["Investigating", "Reading the CI log excerpt"], ["Planning", "Reproducing test_jpy_payout_has_no_minor_units"], ["Editing", "Editing ledger/settlement/payout.py"],
        ["Testing", "Testing: pytest tests/settlement -q"], ["Finalizing", "Writing the summary"]],
      files: ["ledger/settlement/payout.py", "tests/settlement/test_batch.py"],
      review: {
        sub: "GitLab " + DOT + " harborline/ledger !214 " + DOT + " test:unit failure",
        timeline: [["CI failed", "5 min ago"], ["Codex CLI started", "4 min ago"], ["Patch prepared", "2 min ago"], ["Tests finished", "1 min ago"]], waiting: "Ready now",
        totals: ["+11", "&minus;2", "2 files"], files: [["payout.py", "+6", "&minus;2"], ["test_batch.py", "+5", "&minus;0"]], path: "ledger/settlement/payout.py",
        diff: [["", "@", "@@ -1,2 +1,4 @@"], [1, " ", "from dataclasses import dataclass"], [2, "-", "from decimal import Decimal"], [2, "+", "from decimal import ROUND_HALF_EVEN, Decimal"], [3, "+", ""],
          [4, "+", "from ledger.currency import currency_exponent"], ["", "@", "@@ -41,6 +43,8 @@ class Payout:"], [43, " ", "    def to_wire(self) -> dict[str, str]:"],
          [44, "+", "        # JPY has no minor units and BHD has three: use the currency's exponent."], [45, "+", "        quantum = Decimal(1).scaleb(-currency_exponent(self.currency))"],
          [46, " ", "        return {"], [47, " ", "            \"currency\": self.currency,"], [44, "-", "            \"amount\": str(self.amount.quantize(Decimal(\"0.01\"))),"],
          [48, "+", "            \"amount\": str(self.amount.quantize(quantum, ROUND_HALF_EVEN)),"], [49, " ", "            \"reference\": self.reference,"], [50, " ", "        }"]],
        changed: ["Payout.to_wire rounded every currency to two decimals.", "It now quantizes with the currency exponent (JPY 0, EUR 2, BHD 3), and a parametrized test covers all three."],
        agent: "Codex CLI", tests: ["37 passed", "`pytest tests/settlement -q` passed in the task worktree (reported by the agent). Review the changes, then apply the patch to your local branch."],
        noReply: true, head: "Current MR head matches"
      }
    },
    dash: {
      title: "Address Ingrid's review", prov: "gh", provName: "GitHub", repo: "harborline/web-dashboard", num: "#912", file: "PayoutsTable.tsx:87", fileIcon: "doc", id: "mc_f1xa11",
      agent: "claude", agentName: "Claude Code", counts: { inbox: 3, tasks: 2 },
      comment: { who: "ingrid", name: "Ingrid", ago: "2 h ago", html: "<code>pageSize</code> comes straight from the query string. Clamp it (max 200) or anyone can ask for 50k rows in one call." },
      ctx: [["bubble", "Review thread", "1 comment from Ingrid"], ["plusminus", "Relevant diff", "4 files, 217 changes"], ["branch", "CI checks", "1 failing check", "warn"],
        ["cylinder", "Mapped local repository", "web-dashboard (main)"], ["docText", "Project instructions", "CLAUDE.md, AGENTS.md in the checkout (your agent reads it)"]],
      claimed: "Claimed 5 min ago", run: "run_91d7f3",
      phases: [["Investigating", "Reading 4 review threads and the failing e2e check"], ["Planning", "Planning one change per thread"], ["Editing", "Editing PayoutsTable.tsx, exportCsv.ts"],
        ["Testing", "Testing: npm run test:payouts"], ["Finalizing", "Writing one reply per thread"]],
      files: ["src/payouts/PayoutsTable.tsx", "src/payouts/exportCsv.ts", "server/routes/payouts.ts"],
      review: {
        sub: "GitHub " + DOT + " harborline/web-dashboard #912 " + DOT + " Ingrid's requested change",
        timeline: [["Ingrid requested a change", "2 h ago"], ["Claude Code started", "7 min ago"], ["Patch prepared", "3 min ago"], ["Tests finished", "2 min ago"]], waiting: "Ready 2 min ago",
        totals: ["+8", "&minus;5", "3 files"], files: [["PayoutsTable.tsx", "+5", "&minus;3"], ["exportCsv.ts", "+1", "&minus;1"], ["payouts.ts", "+2", "&minus;1"]], path: "src/payouts/PayoutsTable.tsx",
        diff: [["", "@", "@@ -84,3 +84,5 @@ export function PayoutsTable({ query }: Props) {"], [84, "-", "  const page = Number(query.page ?? 1);"], [85, "-", "  const pageSize = Number(query.pageSize ?? 50);"],
          [86, "-", "  const { data, isLoading } = usePayouts({ page, pageSize, search });"], [84, "+", "  const [params, setParams] = useSearchParams();"], [85, "+", "  const page = Number(params.get(\"page\") ?? 1);"],
          [86, "+", "  const pageSize = clamp(Number(params.get(\"pageSize\") ?? 50), 1, MAX_PAGE_SIZE);"], [87, "+", "  const debounced = useDebouncedValue(search, 300);"],
          [88, "+", "  const { data, isLoading } = usePayouts({ page, pageSize, search: debounced });"]],
        covers: [["bubbleFill", "Review comment", "PayoutsTable.tsx:87 &middot; Main item. Each thread gets its own reply."], ["bubbleFill", "Review comment", "Added 8 min ago", 1], ["bubbleFill", "Review comment", "Added 8 min ago", 1],
          ["bubbleFill", "Review comment", "Added 8 min ago", 1], ["xmarkFill", "CI failed", "ci / e2e (chromium) &middot;<br>Added 8 min ago", 1]],
        changed: ["Capped the page size on the server, debounced search, exported amounts as fixed decimals and kept page and search in the URL.", "The failing e2e export test passes again."],
        agent: "Claude Code", tests: ["27 passed", ""], head: "Current PR head matches"
      },
      replies: [["PayoutsTable.tsx:87", "Ingrid", "`pageSize` comes straight from the query string. Clamp it (max 200) or anyone can ask for 50k rows in one call.", "Clamped `pageSize` to 200 on the server and in the hook, so a crafted URL can't pull 50k rows anymore."],
        ["usePayouts.ts:34", "Rahul", "This refetches on every keystroke in the search box. Debounce it, 300 ms like the other tables.", "Search now goes through the shared `useDebouncedValue` hook at 300 ms: one request per pause, not per keystroke."],
        ["exportCsv.ts:19", "Amara", "Amounts go out as floats, so finance gets 2450.1 instead of 2450.10. Export a fixed two-decimal string from the minor units.", "Amounts are now exported as fixed two-decimal strings built from the minor units (2450.10). That also fixes the e2e export test."],
        ["PayoutsTable.tsx:142", "Ingrid", "Keep the page and search in the URL, please. Support shares links to filtered views and they all reset to page 1.", "Page and search now live in the URL (`?page=3&q=refund`), so shared links and refreshes keep their place."]],
      posted: "4 replies posted."
    },
    card: {
      title: "Address Aiko's review", prov: "bb", provName: "Bitbucket", repo: "harborline/mobile-app", num: "#356", file: "PaymentMethodStore.swift:48", fileIcon: "doc", id: "mc_rep1y5",
      agent: "claude", agentName: "Claude Code", counts: { inbox: 6, tasks: 1 },
      comment: { who: "aiko", name: "Aiko", ago: "41 min ago", html: "What happens if the saved card was removed on another device?<br><span class=\"p2\">We'd preselect a method that no longer exists and only fail when they tap Pay.</span>" },
      ctx: [["bubble", "Review thread", "1 comment from Aiko"], ["plusminus", "Relevant diff", "3 files, 54 changes"], ["branch", "CI checks", "All checks passing"],
        ["cylinder", "Mapped local repository", "mobile-app (develop)"], ["docText", "Project instructions", "CLAUDE.md in the checkout (your agent reads it)"]],
      done: "The saved method is now checked against the wallet on load. If it was removed on another device, checkout falls back to the default card instead of failing at Pay.",
      review: {
        sub: "Bitbucket " + DOT + " harborline/mobile-app #356 " + DOT + " Aiko's requested change",
        timeline: [["Aiko requested a change", "41 min ago"], ["Claude Code started", "19 min ago"], ["Patch prepared", "14 min ago"], ["Tests finished", "13 min ago"]], waiting: "Ready 12 min ago",
        totals: ["+13", "&minus;2", "2 files"], files: [["PaymentMethodStore.swift", "+4", "&minus;2"], ["PaymentMethodStoreTests.swift", "+9", "&minus;0"]], path: "Checkout/PaymentMethodStore.swift",
        diff: [["", "@", "@@ -42,6 +42,8 @@ final class PaymentMethodStore {"], [42, " ", "    func preferredMethod() -> PaymentMethod? {"], [43, "-", "        if let id = defaults.string(forKey: Keys.lastMethodID) {"],
          [44, "-", "            return PaymentMethod(savedID: id)"], [43, "+", "        // Removed on another device? Then fall back to the wallet default."], [44, "+", "        if let id = defaults.string(forKey: Keys.lastMethodID),"],
          [45, "+", "           let saved = wallet.methods.first(where: { $0.id == id }) {"], [46, "+", "            return saved"], [47, " ", "        }"], [48, " ", "        return wallet.defaultMethod"], [49, " ", "    }"]],
        changed: ["The saved method is now checked against the wallet on load.", "If it was removed on another device, checkout falls back to the default card instead of failing at Pay."],
        agent: "Claude Code", tests: ["86 passed", "`swift test --filter CheckoutTests` passed in the task worktree (reported by the agent). Review the changes, then apply the patch to your local branch."],
        reply: "Good catch. On load we now check the saved method against the wallet and fall back to the default card if it was removed, so Pay never starts with a stale method. Added a test for it.",
        head: "Current PR head matches"
      },
      sheet: { title: "Post reply on harborline/mobile-app #356", target: "Bitbucket Cloud &middot; sofia-marques &middot; thread &middot; Checkout/PaymentMethodStore.swift:48",
        body: "Good catch. On load we now check the saved method against the wallet and fall back to the default card if it was removed, so Pay never starts with a stale method. Added a test for it." },
      applied: "Patch applied to ~/Code/mobile-app.", posted: "Reply posted to @aiko.t on harborline/mobile-app #356."
    }
  };

  var CMD = function (id) { return "Work on MergeCue task " + id + ". Use MergeCue MCP for context and status updates. Work only in the designated checkout. Stop before publishing anything."; };

  // ---------- Task screen ----------

  function statusPill(st) {
    if (st === "prog") return '<span class="d-tpill p-prog">' + I.sparkles + "In progress</span>";
    if (st === "done") return '<span class="d-tpill p-ready nodot">Done</span>';
    return '<span class="d-tpill p-wait">' + I.clock + "Waiting for agent</span>";
  }
  function taskHeader(s, st) {
    return '<div class="d-tback">' + I.chevL + '</div><div class="d-th"><h3>' + s.title + '</h3><span class="d-tstatus">' + statusPill(st) + "</span>" + ic(I.chevD, "chev") +
      '<span class="d-tdots">' + I.dots + "</span></div>" +
      '<div class="d-tm">' + Mk[s.prov] + "<span>" + s.provName + "</span>" + DOT + "<span>" + s.repo + '</span><u>' + s.num + '</u><span class="bar"></span>' + I[s.fileIcon] + "<span>" + s.file + "</span>" + DOT + '<span class="mono">' + s.id + "</span></div>";
  }
  function contextCard(s) {
    var top = s.log ? '<h4>CI failure</h4><div class="d-cmt log"><div class="h">' + Mk.gl + "<b>CI log</b></div><pre>" + s.log.join("\n") + "</pre></div>"
      : '<h4>Review comment</h4><div class="d-cmt"><div class="h">' + P[s.comment.who] + "<b>" + s.comment.name + "</b><span>" + s.comment.ago + "</span></div><p>" + s.comment.html + "</p></div>";
    return '<div class="d-tl">' + top + '<h4 class="ctxh">Context ready</h4><div class="d-ctx">' + s.ctx.map(function (r) {
      return '<div class="row"><span class="ico">' + I[r[0]] + "</span><p><b>" + r[1] + '</b><span class="' + (r[3] ? "warn" : "") + '">' + r[2] + '</span></p><span class="' + (r[3] ? "d-warn" : "d-ok") + '">' + (r[3] ? I.warnFill : I.check) + "</span></div>";
    }).join("") + "</div></div>";
  }
  function stepper(stage, done) {
    var labels = ["Task created", "Waiting for agent", "In progress", done ? "Done" : "Ready for review"];
    return '<div class="d-stepper s' + stage + (done ? " done" : "") + '"><div class="track"><i class="fill"></i></div>' + labels.map(function (l, i) {
      var cls = i < stage ? "past" : i === stage ? "cur" : "";
      return '<div class="' + cls + '"><span class="dot">' + (i < stage ? I.checkThin : "") + "</span><b>" + l + "</b></div>";
    }).join("") + "</div>";
  }
  function handoffCard(s) {
    var mark = s.agent === "codex" ? Mk.codex : Mk.claude, markW = s.agent === "codex" ? Mk.codexW : Mk.claudeW;
    return '<div class="d-tr d-handoff"><div class="hd"><span class="d-step1">1</span><div><b>Open in your coding agent</b><p>MergeCue has prepared the context for your agent to work on this task.</p></div>' + ic(I.chevU, "up") + "</div>" +
      '<div class="d-agents"><div class="' + (s.agent === "claude" ? "on" : "") + '" data-hit="ag-claude">' + Mk.claude + 'Claude Code</div><div class="' + (s.agent === "codex" ? "on" : "") + '" data-hit="ag-codex">' + Mk.codex + "Codex</div></div>" +
      '<div class="d-cmdl">Command</div><span class="d-tpl">' + I.quoteList + "MergeCue default" + I.chevD + "</span>" +
      '<div class="d-cmd"><span class="d-cmdtext">' + CMD(s.id) + "</span>" + I.copy + "</div>" +
      '<div class="d-link">Add custom instructions</div>' +
      '<div class="d-btnrow"><span class="d-btn pri d-split" data-hit="openagent">' + markW + "Open in " + (s.agent === "codex" ? "Codex" : "Claude Code") + I.arrowR + '<span class="s">' + I.chevD + '</span></span><span class="d-btn sec" data-hit="copycmd">' + I.copy + 'Copy command</span></div><div class="d-link alt">Copy full prompt instead</div>' +
      stepper(1) + '<div class="d-note">' + I.info + "Status changes only after your agent connects.</div></div>";
  }
  function workingCard(s) {
    return '<div class="d-tr d-working"><div class="hd"><span class="ring">' + I.sparkle + '</span><div><b>' + s.agentName + ' is working</b><p>' + s.claimed + " &middot; last heartbeat just now &middot; lease until 13:55 &middot; " + s.run + '</p></div><span class="d-btn sec d-cancel">Cancel task</span></div>' +
      '<div class="d-run"><span class="d-runpill">Investigating</span><span class="d-runtext">' + s.phases[0][1] + '</span><span class="r d-runago">just now</span></div>' +
      '<div class="d-phases">' + s.phases.map(function (p, i) { return '<div data-ph="' + i + '"><i></i>' + p[0] + "</div>"; }).join("") + "</div>" +
      '<div class="d-chg"><b>Changes reported so far</b><div class="d-chgfiles">None yet</div></div><div class="d-act">' + ic(I.chevR, "c") + 'Activity &middot; <span class="d-actn">1</span></div>' +
      stepper(2) + '<div class="d-note">' + I.info + "Updates come from your agent through MergeCue MCP. A missed heartbeat marks the task stale, never done.</div></div>";
  }
  function doneCard(s) {
    return '<div class="d-tr d-donecard"><div class="d-donebox">' + I.checkCircleFill + '<div><b>Done</b><p>' + s.done + '</p><span class="d-reopen">Reopen</span></div></div>' +
      '<div class="d-act">' + ic(I.chevR, "c") + "Activity &middot; 12</div>" + stepper(3, true) + '<div class="d-note">' + I.info + "Status changes only after your agent connects.</div></div>";
  }
  function taskView(key, st) {
    var s = S[key];
    var right = st === "done" ? doneCard(s) : st === "prog" ? workingCard(s) : handoffCard(s);
    return V.sidebar("tasks", s.counts) + '<div class="d-task">' + taskHeader(s, st) + contextCard(s) + '<div class="d-tslot">' + right + "</div></div>";
  }

  // ---------- Patch review screen ----------

  function reviewView(key, applied) {
    var s = S[key], r = s.review;
    var steps = '<div class="d-ms">' + r.timeline.map(function (t) {
      return '<div class="m"><i>' + I.check + "</i><p><b>" + t[0] + "</b><span>" + t[1] + "</span></p></div><u></u>";
    }).join("") + '<div class="cur"><i>' + I.refresh + "</i><p><b>Waiting for your review</b><span>" + r.waiting + "</span></p></div></div>";
    var box = function (icon, title, body, extra) { return '<div class="d-rbox"><div class="h">' + I[icon] + "<b>" + title + "</b>" + (extra || "") + "</div>" + body + "</div>"; };
    var rightCol = (r.covers ? '<div class="d-rbox covers"><div class="h"><b>Covers 5 items</b></div>' + r.covers.map(function (c) {
      return '<div class="cov"><span class="ci">' + I[c[0]] + "</span><p><b>" + c[1] + "</b><span>" + c[2] + "</span></p>" + (c[3] ? I.x : "") + "</div>";
    }).join("") + "</div>" : "") +
      box("docText", "What changed", "<ul>" + r.changed.map(function (c) { return "<li>" + c + "</li>"; }).join("") + (r.risk ? '<li class="risk">' + r.risk + "</li>" : "") + "</ul><small>Summary reported by " + r.agent + "</small>") +
      box("flask", "Tests", r.tests[1] ? "<p>" + r.tests[1] + "</p>" : "", '<span class="d-tpass"><i></i>' + r.tests[0] + "</span>") +
      (r.covers ? "" : box("bubble", "Proposed reply", r.noReply ? '<p class="none">No reply proposed.</p>' : '<div class="q">' + r.reply + '</div><div class="qf">' + I.pencil + "<span>Click the text to edit it</span>" + I.copy + "</div>")) +
      box("branch", r.head, "<p>This patch is based on the latest state of " + s.repo + " " + s.num + ".</p>", '<span class="hk">' + I.checkCircle + "</span>");
    return V.sidebar("tasks", s.counts) + '<div class="d-rmain"><div class="d-rh"><span class="d-rback">' + I.chevL + "</span><h3>Patch ready for review</h3>" +
      '<span class="d-tpill p-ready">' + I.checkCircleFill + "Ready</span>" + ic(I.chevD, "chev") + '<span class="r"><span class="bk">' + I.book + '</span><span class="bk">' + I.listRect + '</span><span class="d-tdots">' + I.dots + "</span></span></div>" +
      '<div class="d-rm">' + r.sub + "</div>" + steps +
      '<div class="d-rcard"><div class="top"><span class="d-segs"><span class="on">Changes</span><span>Tests</span><span>Reply</span></span><span class="tot"><span class="plus">' + r.totals[0] + '</span><span class="minus">' + r.totals[1] + "</span>" + DOT + r.totals[2] + "</span></div>" +
      '<div class="d-files">' + r.files.map(function (f, i) { return '<div class="' + (i ? "" : "on") + '">' + I.doc + "<b>" + f[0] + '</b><span class="plus">' + f[1] + '</span><span class="minus">' + f[2] + "</span></div>"; }).join("") + "</div>" +
      '<div class="d-code"><div class="d-codeh">' + I.doc + "<b>" + r.path + '</b><span class="ib">' + I.dots + "</span></div>" + code(r.diff, "rv") + "</div></div>" +
      '<div class="d-rright"><div class="d-rcol">' + rightCol + "</div></div></div>" +
      '<div class="d-rbar"><span class="d-btn pri big' + (applied ? " done" : "") + '" data-hit="apply">' + (applied ? I.checkCircleFill : I.checkCircle) + '<span class="d-applytx">' + (applied ? "Patch applied" : "Apply reviewed patch") + "</span></span>" +
      '<span class="d-btn sec big ghost" data-hit="discard">' + I.trash + 'Discard</span><span class="d-btn sec big ghost">' + I.uturn + "Send Back with Notes&hellip;</span>" +
      '<span class="pub"><b class="d-pub' + (applied ? " on" : "") + '" data-hit="publish">' + I.share + "Publish changes</b><span>Applies patch first. Publishing comes next.</span></span></div>";
  }

  // ---------- Sheets, banner, menu ----------

  function approvalSheet(key) {
    var s = S[key].sheet;
    return '<div class="d-sheet d-approve"><div class="h"><i>' + I.replyFill + "</i><div><b>" + s.title + "</b><span>" + s.target + "</span></div></div>" +
      '<div class="q">' + s.body + "</div>" +
      '<div class="inf"><span>' + I.info + "MergeCue re-checks the thread and head right before posting.</span><span>" + I.info + "Preview data: approving records your decision, but nothing is written or posted.</span></div>" +
      '<div class="ft"><span class="fp">Fingerprint b19d04e7a6c2&hellip;</span><span class="d-btn sec">Decline</span><span class="d-btn sec">Cancel</span><span class="d-btn pri" data-hit="postreply">Post Reply</span></div></div>';
  }
  function batchSheet() {
    return '<div class="d-sheet d-batch"><div class="h"><i>' + I.bubbles + "</i><div><b>Approve replies on harborline/web-dashboard#912</b><span>Only checked replies are posted, one at a time. MergeCue re-reads each thread right before posting, skips one that changed, and stops if new commits were pushed.</span></div></div>" +
      '<div class="list"><div class="d-repsc">' + S.dash.replies.map(function (r, i) {
        return '<div class="d-rep" data-rep="' + i + '"><div class="t"><span class="d-chk on" data-chk="' + i + '">' + I.check + "</span><b>" + r[0] + "</b><span>&middot; " + r[1] + '</span><span class="d-addr">' + I.checkThin + "Addressed</span></div>" +
          '<div class="c">' + r[2] + '</div><div class="a">' + r[3] + '</div><div class="qf">' + I.pencil + "<span>Click the text to edit it</span>" + I.copy + "</div></div>";
      }).join("") + "</div></div>" +
      '<div class="ft"><span class="muted"><span class="d-chkn">4</span> of 4 replies checked</span><span class="d-btn sec">Cancel</span><span class="d-btn pri" data-hit="postall">Post 4 Replies</span></div></div>';
  }
  // FeedbackSelectionSheet: what Fix all opens, every open comment and failing check, all checked.
  function selectSheet() {
    var row = function (icon, cls, title, who, text) {
      return '<div class="d-rep"><div class="t"><span class="d-chk on">' + I.check + '</span><i class="' + cls + '">' + icon + "</i><b>" + title + "</b>" + (who ? "<span>&middot; " + who + "</span>" : "") + '</div><div class="c">' + text + "</div></div>";
    };
    return '<div class="d-sheet d-batch d-select"><div class="h"><i>' + I.rules + "</i><div><b>Fix feedback on harborline/web-dashboard#912</b><span>Everything you check goes to your agent as one task. You approve each reply before it is posted.</span></div></div>" +
      '<div class="list"><div class="d-repsc">' + S.dash.replies.map(function (r) { return row(I.bubble, "", r[0], r[1], r[2].replace(/`/g, "")); }).join("") +
      row(I.xmarkFill, "bad", "ci / e2e (chromium)", "", "1 of 42 tests failed") + "</div></div>" +
      '<div class="ft"><span class="d-btn sec">Uncheck All</span><span class="muted"></span><span class="d-btn sec">Cancel</span><span class="d-btn pri" data-hit="fixchosen">Fix 4 Comments and 1 Check</span></div></div>';
  }
  function banner(text) {
    return '<div class="d-banner">' + I.checkCircleFill + "<span>" + text + "</span>" + I.x + "</div>";
  }
  function publishMenu(batch) {
    return '<div class="d-menu"><div data-hit="m-post" class="' + (batch ? "" : "hl") + '">' + (batch ? "Review 4 replies&hellip;" : "Post reply&hellip;") + '</div><div class="dis">Resolve thread&hellip;</div><hr><div>Mark done</div></div>';
  }

  // ---------- Debug (?view=…) ----------
  function debug(name, win) {
    var m = name.match(/^(handoff|working|done)-(\w+)$/);
    if (m) return win(taskView(m[2], { handoff: "wait", working: "prog", done: "done" }[m[1]]));
    m = name.match(/^(review|applied)-(\w+)$/);
    if (m) return win('<div class="d-review">' + reviewView(m[2], m[1] === "applied") + "</div>");
    if (name === "sheet-promo" || name === "sheet-card") return '<div class="d-sheethost">' + approvalSheet(name.slice(6)) + "</div>";
    if (name === "select") return '<div class="d-sheethost">' + selectSheet() + "</div>";
    if (name === "batch") return '<div class="d-sheethost">' + batchSheet() + "</div>";
    return "";
  }

  window.MCDemoTask = { S: S, CMD: CMD, taskView: taskView, workingCard: workingCard, doneCard: doneCard, handoffCard: handoffCard, statusPill: statusPill,
    stepper: stepper, reviewView: reviewView, approvalSheet: approvalSheet, batchSheet: batchSheet, selectSheet: selectSheet, banner: banner, publishMenu: publishMenu, debug: debug };
})();
