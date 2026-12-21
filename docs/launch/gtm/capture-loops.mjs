#!/usr/bin/env node
// Record the website's animated sections as launch assets (MP4, square MP4, GIF, stills, PH gallery PNGs).
//
//   node docs/launch/gtm/capture-loops.mjs                  record every shot (light scheme)
//   node docs/launch/gtm/capture-loops.mjs --only feat-     shots whose name contains "feat-"
//   node docs/launch/gtm/capture-loops.mjs --scheme dark    dark appearance
//   node docs/launch/gtm/capture-loops.mjs --list           print the shot list and exit
//   node docs/launch/gtm/capture-loops.mjs --out DIR        output folder (default: $TMPDIR/mergecue-captures)
//   node docs/launch/gtm/capture-loops.mjs --seconds 4      override every shot's length (quick test)
//
// How: serves website/ from a local HTTP server on 127.0.0.1, drives headless Google Chrome over the DevTools
// protocol (Node's built-in WebSocket, no npm packages), records each section with Page.startScreencast at a 16:9
// viewport, then ffmpeg turns the frames into the formats each channel needs (see assets-needed.md). Nothing is
// uploaded anywhere; Chrome runs with a throwaway profile and background networking off.
// Needs: Node 22+, Google Chrome, ffmpeg (with libx264). Outputs are build artifacts: don't commit them.

import { spawn, spawnSync } from "node:child_process";
import { createReadStream, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync, copyFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, extname, join, normalize, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const siteRoot = resolve(here, "../../../website");
const CHROME = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const VIEW = { width: 1600, height: 900, scale: 2 }; // 16:9, recorded at 2x, delivered at 1920x1080

// Shot list. `select` is a CSS selector scrolled to the top of the viewport (minus `offset` px for the sticky nav).
// `scroll` scrolls by that many px over the whole shot, for sections that animate as the page scrolls.
// Section ids come from website/index.html; if one is renamed, the shot is skipped with a warning.
const SHOTS = [
  { name: "hero", select: "#top", seconds: 8, offset: 0, use: "headline + demo start (still for og/press)" },
  { name: "hero-demo", select: "#top", seconds: 30, offset: -560, use: "X/LinkedIn/PH video, PH gallery 1, Reddit GIF" },
  { name: "feat-needs-you", select: "#feat-needs-you", seconds: 14, use: "X clip, PH gallery" },
  { name: "feat-notifications", select: "#feat-notifications", seconds: 16, use: "X clip" },
  { name: "feat-handoff", select: "#feat-handoff", seconds: 16, use: "PH gallery 3, X thread 2/" },
  { name: "feat-prompts", select: "#feat-prompts", seconds: 16, use: "X clip, r/ClaudeAI" },
  { name: "feat-patch", select: "#feat-patch", seconds: 16, use: "PH gallery 4, X thread 3/" },
  { name: "feat-approve", select: "#feat-approve", seconds: 14, use: "PH gallery 6" },
  { name: "feat-checkout", select: "#feat-checkout", seconds: 14, use: "X clip" },
  { name: "feat-review-ai", select: "#feat-review-ai", seconds: 16, use: "X clip" },
  { name: "feat-fix-all", select: "#feat-fix-all", seconds: 16, use: "PH gallery 5, X thread 4/" },
  { name: "feat-red-ci", select: "#feat-red-ci", seconds: 16, use: "X clip, r/codex" },
  { name: "day-cards", select: "#features", seconds: 20, scroll: 1800, use: "X clip, LinkedIn" },
  { name: "agents-mcp", select: "#ag-mcp-title", seconds: 24, offset: 120, use: "r/mcp, X clip, Claude form" },
  { name: "agents-no-mcp", select: "#ag-nomcp-title", seconds: 20, offset: 120, use: "X clip (no MCP)" },
  { name: "privacy", select: "#privacy", seconds: 6, use: "PH gallery 6 (still)" },
  { name: "behind", select: "#behind", seconds: 45, use: "YouTube/PH video, X clip" },
];

const args = process.argv.slice(2);
const flag = (n) => args.includes(n);
const opt = (n, d) => (args.indexOf(n) >= 0 ? args[args.indexOf(n) + 1] : d);
const only = opt("--only", "");
const scheme = opt("--scheme", "light");
const outDir = resolve(opt("--out", join(tmpdir(), "mergecue-captures")), scheme);
const secondsOverride = opt("--seconds", null);

if (flag("--list")) {
  for (const s of SHOTS) console.log(`${s.name.padEnd(20)} ${String(s.seconds).padStart(3)} s  ${s.select.padEnd(22)} ${s.use}`);
  process.exit(0);
}
for (const [what, ok] of [["Google Chrome", existsSync(CHROME)], ["ffmpeg", spawnSync("ffmpeg", ["-version"]).status === 0], ["website/index.html", existsSync(join(siteRoot, "index.html"))]]) {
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
  "--disable-extensions", "--hide-scrollbars", "--mute-audio", "about:blank"], { stdio: "ignore" });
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
const waitEvent = (method, sessionId, ms = 15000) => new Promise((ok) => {
  const l = (msg) => { if (msg.method === method && msg.sessionId === sessionId) { listeners.splice(listeners.indexOf(l), 1); ok(msg.params); } };
  listeners.push(l);
  setTimeout(() => ok(null), ms);
});

const results = [];
for (const shot of SHOTS.filter((s) => s.name.includes(only))) {
  try { results.push(await record(shot)); } catch (e) { console.warn(`! ${shot.name}: ${e.message}`); }
}
console.log(`\nDone. ${results.filter(Boolean).length} shot(s) in ${outDir}`);
cleanup(0);

async function record(shot) {
  const seconds = Number(secondsOverride || shot.seconds);
  const { targetId } = await send("Target.createTarget", { url: "about:blank" });
  const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true });
  const s = (m, p) => send(m, p, sessionId);
  await s("Page.enable");
  await s("Emulation.setDeviceMetricsOverride", { width: VIEW.width, height: VIEW.height, deviceScaleFactor: VIEW.scale, mobile: false });
  await s("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: scheme }, { name: "prefers-reduced-motion", value: "no-preference" }] });
  const loaded = waitEvent("Page.loadEventFired", sessionId);
  await s("Page.navigate", { url: siteURL });
  await loaded;
  await sleep(1500);
  const found = await s("Runtime.evaluate", { returnByValue: true, expression: `(() => {
    const el = document.querySelector(${JSON.stringify(shot.select)});
    if (!el) return false;
    window.scrollTo({ top: el.getBoundingClientRect().top + window.scrollY - ${shot.offset ?? 72}, behavior: 'instant' });
    return true; })()` });
  if (!found.result.value) { await send("Target.closeTarget", { targetId }); throw new Error(`selector ${shot.select} not found, skipped`); }
  await sleep(1200); // let one-time reveals finish before recording

  const dir = join(outDir, shot.name + "-frames");
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  const frames = [];
  listeners.push(async function onFrame(msg) {
    if (msg.method !== "Page.screencastFrame" || msg.sessionId !== sessionId) return;
    const file = join(dir, `f${String(frames.length).padStart(5, "0")}.jpg`);
    writeFileSync(file, Buffer.from(msg.params.data, "base64"));
    frames.push({ file, t: msg.params.metadata.timestamp });
    send("Page.screencastFrameAck", { sessionId: msg.params.sessionId }, sessionId).catch(() => {});
  });
  await s("Page.startScreencast", { format: "jpeg", quality: 92, everyNthFrame: 1 });
  if (shot.scroll) {
    await s("Runtime.evaluate", { expression: `(() => { const y0 = scrollY, d = ${shot.scroll}, T = ${seconds * 1000}, t0 = performance.now();
      const step = (t) => { const k = Math.min(1, (t - t0) / T); scrollTo(0, y0 + d * (k < .5 ? 2*k*k : 1 - Math.pow(-2*k + 2, 2) / 2)); if (k < 1) requestAnimationFrame(step); };
      requestAnimationFrame(step); })()` });
  }
  await sleep(seconds * 1000);
  await s("Page.stopScreencast");
  await sleep(200);
  await send("Target.closeTarget", { targetId });
  if (frames.length < 2) throw new Error("no frames captured");

  // ffmpeg concat list with each frame's real duration, so the timing matches what the page did.
  const list = frames.map((f, i) => `file '${f.file}'\nduration ${Math.max(0.001, ((frames[i + 1]?.t ?? f.t + 1 / 30) - f.t)).toFixed(4)}`).join("\n")
    + `\nfile '${frames.at(-1).file}'\n`;
  writeFileSync(join(dir, "list.txt"), list);
  const base = join(outDir, shot.name);
  const ff = (...a) => { const r = spawnSync("ffmpeg", ["-y", "-loglevel", "error", ...a], { stdio: "inherit" }); if (r.status !== 0) throw new Error("ffmpeg failed"); };
  const src = ["-f", "concat", "-safe", "0", "-i", join(dir, "list.txt")];
  ff(...src, "-vf", "fps=30,scale=1920:1080:flags=lanczos,format=yuv420p", "-c:v", "libx264", "-crf", "18", "-preset", "slow", "-movflags", "+faststart", `${base}.mp4`);
  ff("-i", `${base}.mp4`, "-vf", "crop=ih:ih,scale=1080:1080:flags=lanczos,format=yuv420p", "-c:v", "libx264", "-crf", "20", "-movflags", "+faststart", `${base}-square.mp4`);
  ff("-i", `${base}.mp4`, "-vf", "fps=15,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160[p];[b][p]paletteuse=dither=sierra2_4a", `${base}.gif`);
  copyFileSync(frames.at(-1).file, `${base}-still@2x.jpg`);
  ff("-i", frames.at(-1).file, "-vf", "scale=1270:760:force_original_aspect_ratio=increase:flags=lanczos,crop=1270:760", "-frames:v", "1", `${base}-ph-1270x760.png`);
  rmSync(dir, { recursive: true, force: true });
  console.log(`✓ ${shot.name}: ${frames.length} frames, ${seconds} s`);
  return base;
}

function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }
function cleanup(code) {
  try { ws?.close(); } catch {}
  chrome.kill();
  server.close();
  setTimeout(() => { rmSync(profile, { recursive: true, force: true }); process.exit(code); }, 500);
}
