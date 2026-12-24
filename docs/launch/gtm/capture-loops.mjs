#!/usr/bin/env node
// Record the website's animated sections as launch assets (MP4 1080p, square MP4, GIF, 2x still, PH gallery PNG).
//
//   node docs/launch/gtm/capture-loops.mjs                  record every shot (light scheme)
//   node docs/launch/gtm/capture-loops.mjs --only feat-     shots whose name contains "feat-"
//   node docs/launch/gtm/capture-loops.mjs --only hero,day   exactly these shots
//   node docs/launch/gtm/capture-loops.mjs --scheme dark    dark appearance
//   node docs/launch/gtm/capture-loops.mjs --list           print the shot list and exit
//   node docs/launch/gtm/capture-loops.mjs --site ../mergecue-web/dist/site  a staged site instead of ../mergecue-web/site (a free launch has no Pro badges)
//   node docs/launch/gtm/capture-loops.mjs --out DIR        output folder (default: dist/launch-assets/captures, gitignored)
//   node docs/launch/gtm/capture-loops.mjs --seconds 4      cap every shot's length (quick test)
//   node docs/launch/gtm/capture-loops.mjs --no-stills      skip the reduced-motion stills pass
//   node docs/launch/gtm/capture-loops.mjs --guides [--only NAME] [--scheme dark]   the app's screen guides (below)
//
// --guides records the use cases the app's screen guides show (Sources/MergeCueUI/Resources/Guides, D132): one
// use case of a site scene, cropped to the scene, as a master in dist/launch-assets/guides/<scheme>/. Then
// scripts/encode-guides.sh trims the masters into the app's resources. Re-run both when a scene changes.
//
// How: serves ../mergecue-web/site on 127.0.0.1, drives headless Google Chrome over the DevTools protocol (Node's built-in
// WebSocket, no npm packages) at a 1600x900 viewport and 2x, and records with Page.startScreencast in real time
// (headless Chrome runs requestAnimationFrame normally). ffmpeg then
// re-times the frames by their real timestamps into constant 60 fps video (frames only arrive when something moves;
// during motion the screencast delivers close to 60 a second).
//
// Loops come out as exactly one cycle, so MP4s and GIFs loop seamlessly: an init script wraps the motion kit's
// MC.loop (site/sections/kit.js) and logs every scene start; a "loop" shot records from its stage's first scene
// start to the start after `cycles` runs (sections that show one use case per run need one cycle per use case).
// The hero is trimmed to one pass of its own timeline (window.MCDemo, site/demo/timeline.js). Scroll-driven
// sections (day, behind's horizon) are scrolled smoothly down and held at the end.
// Stills come from a second pass with prefers-reduced-motion, where every section renders its designed still frame.
// The site's nav bar is hidden for section shots. Nothing is uploaded; Chrome runs with a throwaway profile.
// Needs: Node 22+, Google Chrome, ffmpeg (with libx264). Outputs are build artifacts: don't commit them.

import { spawn, spawnSync } from "node:child_process";
import { createReadStream, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, extname, join, normalize, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, "../../..");
const CHROME = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const VIEW = { width: 1600, height: 900, scale: 2 }; // 16:9, recorded at 2x, delivered at 1920x1080
const OUT_W = 1920, K = OUT_W / VIEW.width;

// Shot list. Kinds:
//   loop   { frame, stage, cycles }  frame: element centred in the viewport; stage: the MC.loop stage inside it
//   hero   { seconds? }              one pass of the hero timeline (or the first `seconds`); top: page top, else stage centred
//   scroll { frame, from, to, seconds, hold }  scrolls from frame top + from to frame top + to (px; "end" = bottom - viewport)
//   fixed  { frame, seconds }        frame centred, recorded for `seconds`
const SHOTS = [
  { name: "hero", kind: "hero", top: true, seconds: 12, use: "headline + demo start (X/LinkedIn opener)" },
  { name: "hero-demo", kind: "hero", frame: ".hero-stage", use: "X/LinkedIn/PH video, PH gallery 1, Reddit (full 4-story loop)" },
  { name: "feat-needs-you", kind: "loop", frame: "#feat-needs-you", cycles: 1, use: "X clip, PH gallery" },
  { name: "feat-notifications", kind: "loop", frame: "#feat-notifications", cycles: 1, use: "X clip" },
  { name: "feat-handoff", kind: "loop", frame: "#feat-handoff", cycles: 3, use: "PH gallery 3, X thread 2/" },
  { name: "feat-prompts", kind: "loop", frame: "#feat-prompts", cycles: 1, use: "X clip, r/ClaudeAI" },
  { name: "feat-patch", kind: "loop", frame: "#feat-patch", cycles: 1, use: "PH gallery 4, X thread 3/" },
  { name: "feat-approve", kind: "loop", frame: "#feat-approve", cycles: 1, use: "PH gallery 6" },
  { name: "feat-checkout", kind: "loop", frame: "#feat-checkout", cycles: 1, use: "X clip" },
  { name: "feat-review-ai", kind: "loop", frame: "#feat-review-ai", cycles: 3, use: "X clip" },
  { name: "feat-fix-all", kind: "loop", frame: "#feat-fix-all", cycles: 3, use: "PH gallery 5, X thread 4/" },
  { name: "feat-red-ci", kind: "loop", frame: "#feat-red-ci", cycles: 2, use: "X clip, r/codex" },
  { name: "day", kind: "scroll", frame: "#features", from: 0, to: "end", seconds: 32, hold: 3, use: "X clip, LinkedIn (cards, zoom out, finale)" },
  { name: "agents-mcp", kind: "loop", frame: '.ag-player[data-ag="mcp"]', cycles: 1, use: "r/mcp, X clip, Claude form" },
  { name: "agents-day", kind: "loop", frame: '.ag-day[data-ag="day"]', cycles: 1, use: "X clip (daily MCP moments)" },
  { name: "agents-no-mcp", kind: "loop", frame: '.ag-player[data-ag="prompt"]', cycles: 1, use: "X clip (no MCP)" },
  { name: "behind-title", kind: "scroll", frame: "#behind", from: -700, to: 250, seconds: 9, hold: 3, use: "blog header, X clip (sunrise)" },
  { name: "behind-how", kind: "fixed", frame: ".bh-how", seconds: 39.5, use: "YouTube/PH video, X clip (five tabs)" },
];

// The app's screen guides. `run`: which start of the scene's loop to record (each start shows the next use case);
// `part`: the use case inside a scene that plays them all in one loop; `crop`: what the video shows; `phone`: the
// phone layout (the day cards only loop there). Each master ends where the next use case begins.
const GUIDES = [
  { name: "needs-you", frame: "#feat-needs-you .feat-stage" },
  { name: "notifications", frame: "#feat-notifications .feat-stage" },
  { name: "red-ci", frame: "#feat-red-ci .feat-stage" },
  { name: "handoff", frame: "#feat-handoff .feat-stage" },
  { name: "prompts", frame: "#feat-prompts .feat-stage" },
  { name: "review-ai", frame: "#feat-review-ai .feat-stage" },
  { name: "review-ai-prompt", frame: "#feat-review-ai .feat-stage", run: 4 },
  { name: "fix-all", frame: "#feat-fix-all .feat-stage" },
  { name: "patch", frame: "#feat-patch .feat-stage", crop: "#feat-patch .fb-vp", part: 1 },
  { name: "send-back", frame: "#feat-patch .feat-stage", crop: "#feat-patch .fb-vp", part: 6 },
  { name: "approve", frame: "#feat-approve .feat-stage", crop: "#feat-approve .fb-vp", part: 1 },
  { name: "checkout", frame: "#feat-checkout .feat-stage", crop: "#feat-checkout .fb-vp", part: 3 },
  { name: "handoff-prompt", frame: '.ag-player[data-ag="prompt"]', crop: '.ag-player[data-ag="prompt"] .ax-left' },
  { name: "rules", frame: '.dcard[data-viz="rules"]', crop: '.dcard[data-viz="rules"] .dv', phone: true },
  { name: "digest", frame: '.dcard[data-viz="digest"]', crop: '.dcard[data-viz="digest"] .dv', phone: true },
  { name: "quiet", frame: '.dcard[data-viz="quiet"]', crop: '.dcard[data-viz="quiet"] .dv', phone: true },
  { name: "thread", frame: '.dcard[data-viz="thread"]', crop: '.dcard[data-viz="thread"] .dv', phone: true },
  { name: "providers", frame: '.dcard[data-viz="providers"]', crop: '.dcard[data-viz="providers"] .dv', phone: true },
];

const args = process.argv.slice(2);
const flag = (n) => args.includes(n);
const opt = (n, d) => (args.indexOf(n) >= 0 ? args[args.indexOf(n) + 1] : d);
const only = opt("--only", "");
const scheme = opt("--scheme", "light");
const siteRoot = resolve(opt("--site", join(repo, "../mergecue-web/site")));
const guides = flag("--guides");
const outDir = resolve(opt("--out", join(repo, guides ? "dist/launch-assets/guides" : "dist/launch-assets/captures")), scheme);
const cap = opt("--seconds", null) ? Number(opt("--seconds")) : null;
const MAX_SECONDS = 180;

if (flag("--list")) {
  for (const s of SHOTS) console.log(`${s.name.padEnd(20)} ${s.kind.padEnd(7)} ${(s.frame || "#top").padEnd(30)} ${s.use}`);
  process.exit(0);
}
for (const [what, ok] of [["Google Chrome", existsSync(CHROME)], ["ffmpeg", spawnSync("ffmpeg", ["-version"]).status === 0], ["the website (clone mergecue-web next to this repository, or --site DIR)", existsSync(join(siteRoot, "index.html"))]]) {
  if (!ok) { console.error(`missing: ${what}`); process.exit(1); }
}
mkdirSync(outDir, { recursive: true });

// --- static server (127.0.0.1 only) -----------------------------------------------------------------------------
const TYPES = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".mjs": "text/javascript", ".json": "application/json",
  ".png": "image/png", ".jpg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml", ".mp4": "video/mp4", ".webm": "video/webm", ".woff2": "font/woff2" };
const server = createServer((req, res) => {
  let path = normalize(decodeURIComponent(new URL(req.url, "http://x").pathname));
  if (path.endsWith("/")) path += "index.html";
  const file = join(siteRoot, path);
  if (!file.startsWith(siteRoot) || !existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "Content-Type": TYPES[extname(file)] || "application/octet-stream" });
  createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const siteURL = `http://127.0.0.1:${server.address().port}/`;

// --- Chrome over the DevTools protocol ---------------------------------------------------------------------------
const profile = mkdtempSync(join(tmpdir(), "mc-chrome-"));
const chrome = spawn(CHROME, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run",
  "--no-default-browser-check", "--disable-background-networking", "--disable-component-update", "--disable-sync",
  "--disable-extensions", "--hide-scrollbars", "--mute-audio", "--disable-background-timer-throttling",
  "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows", "about:blank"], { stdio: "ignore" });
const portFile = join(profile, "DevToolsActivePort");
for (let i = 0; i < 100 && !existsSync(portFile); i++) await sleep(100);
if (!existsSync(portFile)) { console.error("Chrome did not start"); cleanup(1); }
const [port, wsPath] = readFileSync(portFile, "utf8").trim().split("\n");
const ws = new WebSocket(`ws://127.0.0.1:${port}${wsPath}`);
await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let nextId = 1;
const pending = new Map();
const listeners = [];
ws.onmessage = (m) => {
  const msg = JSON.parse(m.data);
  if (msg.id && pending.has(msg.id)) {
    const { resolve: ok, reject } = pending.get(msg.id);
    pending.delete(msg.id);
    msg.error ? reject(new Error(msg.error.message)) : ok(msg.result);
  } else if (msg.method) listeners.forEach((l) => l(msg));
};
const send = (method, params = {}, sessionId) => new Promise((ok, reject) => {
  const id = nextId++;
  pending.set(id, { resolve: ok, reject });
  ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
});
const waitEvent = (method, sessionId, ms = 20000) => new Promise((ok) => {
  const l = (msg) => { if (msg.method === method && msg.sessionId === sessionId) { listeners.splice(listeners.indexOf(l), 1); ok(msg.params); } };
  listeners.push(l);
  setTimeout(() => ok(null), ms);
});

// Runs before the page's own scripts: logs MC.loop scene starts, hides the nav, and can scroll before first paint.
const initScript = (cfg) => `(() => {
  const starts = window.__mcStarts = [];
  let mc;
  Object.defineProperty(window, "MC", { configurable: true, get() { return mc; }, set(v) {
    if (v && typeof v.loop === "function" && !v.__capWrapped) {
      const orig = v.loop;
      v.loop = (stage, scene, o) => orig(stage, (ctx) => { starts.push({ el: stage, t: Date.now() }); return scene(ctx); }, o);
      v.__capWrapped = true;
    }
    mc = v;
  } });
  const cfg = ${JSON.stringify(cfg)};
  document.addEventListener("DOMContentLoaded", () => {
    const css = [];
    if (cfg.hideNav) css.push(".site-header, .skip-link { visibility: hidden !important; }");
    // Feature rows: only the row itself, not the section title or the neighbouring rows peeking in.
    if (cfg.isolate) css.push("body * { visibility: hidden !important; } " + cfg.isolate + ", " + cfg.isolate + " * { visibility: visible !important; }");
    if (css.length) { const s = document.createElement("style"); s.textContent = css.join(" "); document.head.appendChild(s); }
    if (cfg.center) { const el = document.querySelector(cfg.center); if (el) { const r = el.getBoundingClientRect();
      scrollTo({ top: r.top + scrollY - (innerHeight - Math.min(r.height, innerHeight)) / 2, behavior: "instant" }); } }
  });
})();`;

async function openTab({ reduced = false, init = {}, view = VIEW }) {
  const { targetId } = await send("Target.createTarget", { url: "about:blank" });
  const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true });
  const s = (m, p) => send(m, p, sessionId);
  await s("Page.enable");
  await s("Emulation.setDeviceMetricsOverride", { width: view.width, height: view.height, deviceScaleFactor: view.scale, mobile: false });
  await s("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: scheme }, { name: "prefers-reduced-motion", value: reduced ? "reduce" : "no-preference" }] });
  await s("Page.addScriptToEvaluateOnNewDocument", { source: initScript(init) });
  const evaluate = async (expression) => {
    const r = await s("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result.value;
  };
  const go = async (url) => { const loaded = waitEvent("Page.loadEventFired", sessionId); await s("Page.navigate", { url }); await loaded; };
  return { s, sessionId, evaluate, go, close: () => send("Target.closeTarget", { targetId }) };
}

// Centre `sel` in the viewport (or put its top at the top when it is taller than the viewport); returns its box.
const centreExpr = (sel) => `(() => { const el = document.querySelector(${JSON.stringify(sel)}); if (!el) return null;
  const r0 = el.getBoundingClientRect();
  scrollTo({ top: r0.top + scrollY - Math.max(0, (innerHeight - r0.height) / 2), behavior: "instant" });
  const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; })()`;

const results = [];
for (const shot of (guides ? GUIDES : SHOTS).filter((s) => ((guides && only) || only.includes(",") ? only.split(",").includes(s.name) : s.name.includes(only)))) {
  try { results.push(await (guides ? recordGuide(shot) : record(shot))); } catch (e) { console.warn(`! ${shot.name}: ${e.message}`); }
}
console.log(`\nDone. ${results.filter(Boolean).length} shot(s) in ${outDir}`);
cleanup(0);

async function record(shot) {
  const isHero = shot.kind === "hero";
  const isolate = shot.frame && shot.frame.startsWith("#feat-") ? shot.frame : null;
  const tab = await openTab({ init: { hideNav: !isHero || !shot.top, isolate, center: isHero && !shot.top ? ".hero-stage" : null } });
  const dir = join(outDir, shot.name + "-frames");
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  const frames = [];
  const onFrame = (msg) => {
    if (msg.method !== "Page.screencastFrame" || msg.sessionId !== tab.sessionId) return;
    const file = join(dir, `f${String(frames.length).padStart(5, "0")}.jpg`);
    writeFileSync(file, Buffer.from(msg.params.data, "base64"));
    frames.push({ file, t: msg.params.metadata.timestamp });
    send("Page.screencastFrameAck", { sessionId: msg.params.sessionId }, tab.sessionId).catch(() => {});
  };
  listeners.push(onFrame);
  const startCast = () => tab.s("Page.startScreencast", { format: "jpeg", quality: 90, everyNthFrame: 1 });
  let a, b, box = null; // trim window, wall-clock seconds; box = framed element in viewport px (square crop)

  if (isHero) {
    await startCast(); // before navigation, so the timeline's first frame is on tape
    await tab.go(siteURL);
    await sleep(400);
    const t = await tab.evaluate("window.MCDemo ? MCDemo.time() : null");
    if (t == null) throw new Error("hero demo did not start (needs a viewport wider than 900 px)");
    a = Date.now() / 1000 - t + 0.15;
    const total = cap ?? shot.seconds ?? (await tab.evaluate("MCDemo.duration"));
    b = a + total;
    await sleep(Math.max(0, (b - Date.now() / 1000) * 1000) + 300);
    if (!shot.top) box = await tab.evaluate(`(() => { const r = document.querySelector(".st-scaler").getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; })()`);
  } else {
    await tab.go(siteURL);
    await sleep(1200);
    const exists = await tab.evaluate(`!!document.querySelector(${JSON.stringify(shot.frame)})`);
    if (!exists) { await tab.close(); throw new Error(`selector ${shot.frame} not found, skipped`); }
    await startCast();
    await sleep(300);
    if (shot.kind === "loop") {
      // Bring the stage on screen once so lazily built scenes get their real size, scroll away (the loop pauses),
      // then frame it again: the loop restarts from its first scene, which is where the clip begins.
      await tab.evaluate(centreExpr(shot.frame));
      await sleep(1500);
      await tab.evaluate(`scrollTo({ top: 0, behavior: "instant" })`);
      await sleep(700);
      const since = Date.now();
      box = await tab.evaluate(centreExpr(shot.frame));
      // Square crop: centred on the animated stage of a feature row, else on the frame.
      box = (await tab.evaluate(`(() => { const st = document.querySelector(${JSON.stringify(shot.frame + " .feat-stage")}); if (!st) return null;
        const r = st.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; })()`)) || box;
      const count = `(() => { const root = document.querySelector(${JSON.stringify(shot.frame)});
        return window.__mcStarts.filter((s) => s.t >= ${since} && root.contains(s.el)).map((s) => s.t / 1000); })()`;
      const deadline = Date.now() + (cap ? cap * 1000 + 4000 : MAX_SECONDS * 1000);
      let starts = [];
      for (;;) {
        await sleep(250);
        starts = await tab.evaluate(count);
        if (starts.length >= shot.cycles + 1) break;
        if (cap && starts.length && Date.now() / 1000 > starts[0] + cap) break;
        if (Date.now() > deadline) break;
      }
      if (!starts.length) throw new Error("the loop never started (is the stage inside the frame?)");
      a = starts[0];
      b = starts.length >= shot.cycles + 1 ? starts[shot.cycles] : Date.now() / 1000;
      if (cap) b = Math.min(b, a + cap);
      if (starts.length < shot.cycles + 1 && !cap) console.warn(`  ${shot.name}: only ${starts.length - 1} full cycle(s) before the ${MAX_SECONDS} s limit`);
    } else if (shot.kind === "scroll") {
      const seconds = cap ?? shot.seconds;
      const range = await tab.evaluate(`(() => { const el = document.querySelector(${JSON.stringify(shot.frame)}); const top = el.getBoundingClientRect().top + scrollY;
        const to = ${JSON.stringify(shot.to)} === "end" ? top + el.offsetHeight - innerHeight : top + ${Number(shot.to) || 0};
        return { from: top + ${shot.from}, to }; })()`);
      await tab.evaluate(`scrollTo({ top: ${range.from}, behavior: "instant" })`);
      await sleep(800);
      a = Date.now() / 1000;
      await tab.evaluate(`(() => { const y0 = ${range.from}, d = ${range.to - range.from}, T = ${seconds * 1000}, t0 = performance.now();
        const step = (t) => { const k = Math.min(1, (t - t0) / T); const e = k - Math.sin(2 * Math.PI * k) / (2 * Math.PI);
          scrollTo({ top: y0 + d * e, behavior: "instant" }); if (k < 1) requestAnimationFrame(step); };
        requestAnimationFrame(step); })()`);
      b = a + 0.8 + seconds + (shot.hold ?? 2);
      a -= 0.8;
      await sleep((b - Date.now() / 1000) * 1000 + 300);
    } else {
      box = await tab.evaluate(centreExpr(shot.frame));
      await sleep(400);
      a = Date.now() / 1000;
      b = a + (cap ?? shot.seconds);
      await sleep((b - a) * 1000 + 300);
    }
  }
  await tab.s("Page.stopScreencast");
  await sleep(200);
  listeners.splice(listeners.indexOf(onFrame), 1);
  await tab.close();

  // Frames inside [a, b). The first frame painted after `a` starts the clip (the one before it can still show the
  // page before the scroll that started the loop).
  const i0 = frames.findIndex((f) => f.t >= a);
  if (i0 < 0) throw new Error("no frames in the trim window");
  const clip = frames.slice(i0).filter((f) => f.t < b);
  if (clip.length < 2) throw new Error("no frames captured");
  const gaps = clip.slice(1).map((f, i) => f.t - clip[i].t);
  const fps = (clip.length - 1) / (clip.at(-1).t - clip[0].t);
  const list = clip.map((f, i) => {
    const start = i === 0 ? a : f.t;
    const end = clip[i + 1]?.t ?? b;
    return `file '${f.file}'\nduration ${Math.max(0.001, end - start).toFixed(4)}`;
  }).join("\n") + `\nfile '${clip.at(-1).file}'\n`;
  writeFileSync(join(dir, "list.txt"), list);

  const base = join(outDir, shot.name);
  const ff = (...x) => { const r = spawnSync("ffmpeg", ["-y", "-loglevel", "error", ...x], { stdio: "inherit" }); if (r.status !== 0) throw new Error("ffmpeg failed"); };
  const src = ["-f", "concat", "-safe", "0", "-i", join(dir, "list.txt")];
  ff(...src, "-vf", "fps=60,scale=1920:1080:flags=lanczos,format=yuv420p", "-c:v", "libx264", "-crf", "18", "-preset", "slow",
    "-tune", "animation", "-movflags", "+faststart", `${base}.mp4`);
  // Square: centred on the animated element when there is one, else on the frame.
  const cx = box ? Math.round((box.x + box.w / 2) * K) : OUT_W / 2;
  const x0 = Math.max(0, Math.min(OUT_W - 1080, cx - 540));
  ff("-i", `${base}.mp4`, "-vf", `crop=1080:1080:${x0}:0,format=yuv420p`, "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-movflags", "+faststart", `${base}-square.mp4`);
  ff("-i", `${base}.mp4`, "-vf", "fps=12,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle", `${base}.gif`);
  rmSync(dir, { recursive: true, force: true });

  if (!flag("--no-stills")) await still(shot, base);
  const secs = (b - a).toFixed(1);
  console.log(`✓ ${shot.name}: ${secs} s, ${clip.length} frames, ${fps.toFixed(1)} fps captured (max gap ${(Math.max(...gaps) * 1000).toFixed(0)} ms)`);
  return base;
}

// One use case of a scene, cropped to it: a high quality master the encode script trims.
async function recordGuide(shot) {
  // Phone cards are small, so they are recorded at a higher scale to stay sharp when the app enlarges them.
  const view = shot.phone ? { width: 390, height: 844, scale: 4 } : { width: 1600, height: 900, scale: 2 };
  const crop = JSON.stringify(shot.crop ?? shot.frame);
  const tab = await openTab({ view, init: { hideNav: true, isolate: shot.crop ?? shot.frame } });
  await tab.go(siteURL);
  await tab.evaluate("document.fonts.ready.then(() => 1)");
  await sleep(1200);
  if (!(await tab.evaluate(`!!document.querySelector(${crop})`))) { await tab.close(); throw new Error(`${crop} not found`); }
  const dir = join(outDir, shot.name + "-frames");
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  const frames = [];
  const onFrame = (msg) => {
    if (msg.method !== "Page.screencastFrame" || msg.sessionId !== tab.sessionId) return;
    const file = join(dir, `f${String(frames.length).padStart(5, "0")}.jpg`);
    writeFileSync(file, Buffer.from(msg.params.data, "base64"));
    frames.push({ file, t: msg.params.metadata.timestamp });
    send("Page.screencastFrameAck", { sessionId: msg.params.sessionId }, tab.sessionId).catch(() => {});
  };
  listeners.push(onFrame);
  await tab.s("Page.startScreencast", { format: "jpeg", quality: 95, everyNthFrame: 1 });
  // Each time a scene comes back on screen its loop starts over with the next use case.
  const starts = `window.__mcStarts.filter((s) => { const f = document.querySelector(${JSON.stringify(shot.frame)}); return f.contains(s.el) || s.el.contains(f); }).map((s) => s.t / 1000)`;
  const startTimes = () => tab.evaluate(starts);
  if (shot.phone) await tab.evaluate(`(() => { const c = document.querySelector(${JSON.stringify(shot.frame)}), viz = c._viz;
    c._viz = Object.assign(Object.create(viz), { reset(v) { window.__mcStarts.push({ el: c, t: Date.now() }); return viz.reset(v); } }); })()`);
  const waitFor = async (check, what, seconds) => {
    for (const deadline = Date.now() + seconds * 1000; Date.now() < deadline; await sleep(30)) {
      const value = await check();
      if (value) return value;
    }
    throw new Error(what);
  };
  let a = null;
  for (let run = 1; run <= (shot.run ?? 1); run++) {
    const before = (await startTimes()).length;
    await tab.evaluate(centreExpr(shot.frame));
    a = await waitFor(async () => { const t = await startTimes(); return t.length > before && t.at(-1); }, "the scene never started", 5);
    if (run < (shot.run ?? 1)) { await sleep(500); await tab.evaluate(`scrollTo({ top: 0, behavior: "instant" })`); await sleep(700); }
  }
  const part = () => tab.evaluate(`[...document.querySelectorAll(${JSON.stringify(shot.frame + " .fb-cap .dots i")})].findIndex((d) => d.classList.contains("on")) + 1`);
  if (shot.part > 1) { await waitFor(async () => (await part()) === shot.part, `use case ${shot.part} never came`, MAX_SECONDS); a = Date.now() / 1000; }
  // A day card is caught mid-scroll the first time: record its second round.
  if (shot.phone) a = await waitFor(async () => (await startTimes()).find((t) => t > a + 1), "the card never looped", 30);
  const begun = Date.now() / 1000;
  // The use case is over when the scene starts again or moves to its next one (which first fades this one out).
  let b = await waitFor(async () => {
    const next = (await startTimes()).find((t) => t > begun);
    if (next) return next;
    return shot.part && begun + 1.5 < Date.now() / 1000 && (await part()) !== shot.part ? Date.now() / 1000 : null;
  }, "the use case never ended", MAX_SECONDS);
  if (shot.part) b -= 0.4;
  const r = await tab.evaluate(`(() => { const r = document.querySelector(${crop}).getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; })()`);
  await tab.s("Page.stopScreencast");
  await sleep(200);
  listeners.splice(listeners.indexOf(onFrame), 1);
  await tab.close();
  const clip = frames.filter((f) => f.t >= a && f.t < b);
  if (clip.length < 2) throw new Error("no frames captured");
  writeFileSync(join(dir, "list.txt"), clip.map((f, i) => `file '${f.file}'\nduration ${Math.max(0.001, (clip[i + 1]?.t ?? b) - (i ? f.t : a)).toFixed(4)}`).join("\n") + `\nfile '${clip.at(-1).file}'\n`);
  // Room around the scene for its shadows (they fall downward) and for what slides past its edge.
  const side = shot.phone ? 20 : 44, top = shot.phone ? 20 : 24, bottom = shot.phone ? 20 : 64, px = (v) => Math.round(v * view.scale / 2) * 2;
  const x = Math.max(0, r.x - side), y = Math.max(0, r.y - top);
  const w = Math.min(view.width - x, r.w + side * 2), h = Math.min(view.height - y, r.h + top + bottom);
  const out = join(outDir, `${shot.name}.mp4`);
  // Chrome may deliver screencast frames below the device scale: bring them back to it before cropping.
  const ff = spawnSync("ffmpeg", ["-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", join(dir, "list.txt"),
    "-vf", `fps=60,scale=${view.width * view.scale}:${view.height * view.scale}:flags=lanczos,crop=${px(w)}:${px(h)}:${px(x)}:${px(y)},format=yuv420p`,
    "-t", (b - a).toFixed(3), "-c:v", "libx264", "-crf", "12", "-preset", "fast", out], { stdio: "inherit" });
  if (ff.status !== 0) throw new Error("ffmpeg failed");
  rmSync(dir, { recursive: true, force: true });
  console.log(`✓ ${shot.name}: ${(b - a).toFixed(1)} s, ${(clip.length / (b - a)).toFixed(0)} fps, ${Math.round(w)}x${Math.round(h)}`);
  return out;
}

// The designed still: same framing, prefers-reduced-motion, 2x screenshot.
async function still(shot, base) {
  const isHero = shot.kind === "hero";
  const isolate = shot.frame && shot.frame.startsWith("#feat-") ? shot.frame : null;
  const tab = await openTab({ reduced: true, init: { hideNav: !isHero || !shot.top, isolate } });
  await tab.go(siteURL);
  await sleep(1200);
  if (isHero && !shot.top) await tab.evaluate(centreExpr(".hero-stage"));
  else if (shot.kind === "scroll") await tab.evaluate(`document.querySelector(${JSON.stringify(shot.frame)}).scrollIntoView({ block: "start", behavior: "instant" })`);
  else if (!isHero) await tab.evaluate(centreExpr(shot.frame));
  await sleep(700);
  const png = join(outDir, `${shot.name}-still.png`);
  writeFileSync(png, Buffer.from((await tab.s("Page.captureScreenshot", { format: "png" })).data, "base64"));
  await tab.close();
  const ff = (...x) => { const r = spawnSync("ffmpeg", ["-y", "-loglevel", "error", ...x], { stdio: "inherit" }); if (r.status !== 0) throw new Error("ffmpeg failed"); };
  ff("-i", png, "-q:v", "2", `${base}-still@2x.jpg`);
  ff("-i", png, "-vf", "scale=1270:760:force_original_aspect_ratio=increase:flags=lanczos,crop=1270:760", "-frames:v", "1", `${base}-ph-1270x760.png`);
  rmSync(png, { force: true });
}

function sleep(ms) { return new Promise((r) => setTimeout(r, Math.max(0, ms))); }
function cleanup(code) {
  try { ws?.close(); } catch {}
  chrome.kill();
  server.close();
  setTimeout(() => { rmSync(profile, { recursive: true, force: true }); process.exit(code); }, 500);
}
