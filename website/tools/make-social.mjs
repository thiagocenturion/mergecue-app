#!/usr/bin/env node
// Social and launch stills from the live hero demo: og-image.jpg for the site, plus Product Hunt gallery bases, an
// X/LinkedIn still and a square still for the launch (outside the repo), and the press page's image downloads
// (website/press/: window frames on a transparent background, app icon, menu bar glyphs).
//
//   node website/tools/make-social.mjs                     # og-image.jpg + every still (light), default out dir
//   node website/tools/make-social.mjs --out DIR           # stills folder (default: dist/launch-assets/stills)
//   node website/tools/make-social.mjs --domain mergecue.app
//   node website/tools/make-social.mjs --og-only           # only website/assets/og-image.jpg
//
// How: serves website/ on 127.0.0.1, opens the hero at `?t=<seconds>` (the demo's deterministic frame seek, paused,
// satellites out) in headless Chrome at 2x, captures the window and its satellites on a transparent background, then
// lays each image out in a small HTML template (headline, brand, sample-data label) and screenshots that at 2x.
// sips (macOS) downsizes and converts to JPEG. Nothing leaves the machine. Needs Node 22+, Google Chrome, sips.
import { spawn, spawnSync } from "node:child_process";
import { createReadStream, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, extname, join, normalize, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(here, "..");
const repo = resolve(site, "..");
const CHROME = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const args = process.argv.slice(2);
const opt = (n, d) => (args.indexOf(n) >= 0 ? args[args.indexOf(n) + 1] : d);
const out = resolve(opt("--out", join(repo, "dist/launch-assets/stills")));
const domain = opt("--domain", "mergecue.app");
const ogOnly = args.includes("--og-only");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Hero frames (seconds into the demo loop) and what each one shows. Pick new ones from a contact sheet if the
// demo's timeline changes (website/demo/timeline.js).
const FRAMES = {
  inbox: 8,      // inbox: GitHub, GitLab and Bitbucket items, Tomás' change request selected, Fix now
  handoff: 10,   // "Open in your coding agent" card, MCP command, Claude Code
  working: 22,   // Claude Code working over MergeCue MCP, terminal with mergecue.* tool calls
  patch: 34,     // Patch ready for review: diff, 63 passed, proposed reply
  approve: 43,   // "Post reply" approval sheet, its button reads "Post Reply"
  fixall: 117,   // Fix all feedback: four replies approved together
};
// Satellites to leave out of a frame (the agent's terminal is still empty before the handoff).
const HIDE = { inbox: ".sat-term", handoff: ".sat-term" };
// Outputs: [file, template, frame, scheme, headline]. Headlines follow docs/launch/gtm/product-hunt.md.
const OUTPUTS = [
  ["og-image", "og", "working", "dark", "Review comments and red CI, handed to your agent."],
  ["og-image-light", "og", "working", "light", "Review comments and red CI, handed to your agent."],
  ["ph-1-handed-to-your-agent", "ph", "working", "light", "PR feedback, handed to your agent"],
  ["ph-2-one-list", "ph", "inbox", "light", "GitHub, GitLab and Bitbucket. One list."],
  ["ph-3-one-click", "ph", "handoff", "light", "One click to Claude Code or Codex"],
  ["ph-4-read-the-patch", "ph", "patch", "light", "Read the patch, then decide"],
  ["ph-5-every-comment", "ph", "fixall", "light", "Every comment, one task"],
  ["ph-6-nothing-leaves", "ph", "approve", "light", "Nothing leaves without you"],
  ["x-still", "x", "working", "dark", "Review comments and red CI, handed to your agent."],
  ["square-still", "square", "working", "light", "PR feedback, handed to your agent"],
];
const SIZES = { og: [1200, 630], ph: [1270, 760], x: [1600, 900], square: [1080, 1080] };

// ---- static server ----
const TYPES = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".json": "application/json", ".png": "image/png",
  ".jpg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml" };
const server = createServer((req, res) => {
  let path = normalize(decodeURIComponent(new URL(req.url, "http://x").pathname));
  if (path.endsWith("/")) path += "index.html";
  const file = join(site, path);
  if (!file.startsWith(site) || !existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "Content-Type": TYPES[extname(file)] || "application/octet-stream" });
  createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const base = `http://127.0.0.1:${server.address().port}/`;

// ---- Chrome over CDP ----
const profile = mkdtempSync(join(tmpdir(), "mc-social-"));
const chrome = spawn(CHROME, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run",
  "--no-default-browser-check", "--disable-background-networking", "--disable-component-update", "--disable-sync",
  "--disable-extensions", "--hide-scrollbars", "about:blank"], { stdio: "ignore" });
const portFile = join(profile, "DevToolsActivePort");
for (let i = 0; i < 100 && !existsSync(portFile); i++) await sleep(100);
const [port, wsPath] = readFileSync(portFile, "utf8").trim().split("\n");
const ws = new WebSocket(`ws://127.0.0.1:${port}${wsPath}`);
await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let nextId = 1;
const pending = new Map(), listeners = [];
ws.onmessage = (m) => {
  const msg = JSON.parse(m.data);
  if (msg.id && pending.has(msg.id)) { const p = pending.get(msg.id); pending.delete(msg.id); msg.error ? p.reject(new Error(msg.error.message)) : p.ok(msg.result); }
  else if (msg.method) listeners.forEach((l) => l(msg));
};
const send = (method, params = {}, sessionId) => new Promise((ok, reject) => {
  const id = nextId++; pending.set(id, { ok, reject });
  ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
});
async function openPage(width, height, scheme) {
  const { targetId } = await send("Target.createTarget", { url: "about:blank" });
  const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true });
  const s = (m, p) => send(m, p, sessionId);
  await s("Page.enable");
  await s("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 2, mobile: false });
  await s("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: scheme }, { name: "prefers-reduced-motion", value: "no-preference" }] });
  await s("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
  const go = async (url) => {
    const loaded = new Promise((ok) => { const l = (msg) => { if (msg.method === "Page.loadEventFired" && msg.sessionId === sessionId) { listeners.splice(listeners.indexOf(l), 1); ok(); } }; listeners.push(l); });
    await s("Page.navigate", { url }); await loaded;
  };
  const evaluate = async (expression) => (await s("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true })).result.value;
  const shot = async (clip) => Buffer.from((await s("Page.captureScreenshot", { format: "png", ...(clip ? { clip, captureBeyondViewport: true } : {}) })).data, "base64");
  return { go, evaluate, shot, close: () => send("Target.closeTarget", { targetId }) };
}

// Only the hero window and its satellites, on a transparent page.
const ISOLATE = `
  html, body, main, .hero { background: transparent !important; }
  .site-header, .skip-link, .hero .aurora, .hero-copy, .visually-hidden { visibility: hidden !important; }
  .hero-stage::before { display: none !important; }
  main > section:not(.hero), .site-footer { display: none !important; }`;

const work = mkdtempSync(join(tmpdir(), "mc-social-work-"));
mkdirSync(out, { recursive: true });
const frameFile = {};
async function captureFrame(name, scheme) {
  const key = `${name}-${scheme}`;
  if (frameFile[key]) return frameFile[key];
  const p = await openPage(1900, 1200, scheme);
  await p.go(`${base}?t=${FRAMES[name]}`);
  await p.evaluate(`(() => { const st = document.createElement('style'); st.textContent = ${JSON.stringify(ISOLATE)}; document.head.appendChild(st);
    ${HIDE[name] ? `document.querySelectorAll(${JSON.stringify(HIDE[name])}).forEach((el) => { el.style.display = 'none'; });` : ""}
    document.querySelector('.hero-stage').scrollIntoView({ block: 'center', behavior: 'instant' }); })()`);
  await sleep(900);
  const r = await p.evaluate(`(() => { const r = document.querySelector('.st-scaler').getBoundingClientRect(); return { x: r.left + scrollX, y: r.top + scrollY, w: r.width, h: r.height }; })()`);
  // The satellites stick out about 220 px left and right of the window, and a little above it.
  const clip = { x: r.x - 240, y: r.y - 60, width: r.w + 480, height: r.h + 110, scale: 1 };
  const file = join(work, `${key}.png`);
  writeFileSync(file, await p.shot(clip));
  await p.close();
  frameFile[key] = file;
  return file;
}

const ICON = `file://${join(site, "assets/icon-256.png")}`;
function template(kind, img, scheme, headline) {
  const [W, H] = SIZES[kind];
  const dark = scheme === "dark";
  const bg = dark
    ? "radial-gradient(60% 80% at 0% 100%, rgba(56,200,245,.28), transparent 65%), radial-gradient(55% 75% at 100% 0%, rgba(139,92,246,.42), transparent 62%), radial-gradient(70% 60% at 55% -10%, rgba(59,130,246,.35), transparent 65%), linear-gradient(160deg, #101a3c 0%, #0b1020 55%, #160f33 100%)"
    : "radial-gradient(55% 70% at 0% 100%, rgba(56,200,245,.22), transparent 65%), radial-gradient(50% 70% at 100% 0%, rgba(139,92,246,.22), transparent 62%), radial-gradient(70% 60% at 55% -10%, rgba(59,130,246,.18), transparent 65%), #f3f5fa";
  const ink = dark ? "#f5f7ff" : "#0f172a", sub = dark ? "rgba(226,232,255,.74)" : "#475569";
  const grad = "linear-gradient(90deg, #22b8f0, #6366f1 55%, #8b5cf6)";
  const common = `*{box-sizing:border-box;margin:0} html,body{width:${W}px;height:${H}px;overflow:hidden}
    body{background:${bg};font-family:-apple-system,BlinkMacSystemFont,"SF Pro Display","Helvetica Neue",sans-serif;color:${ink};-webkit-font-smoothing:antialiased;position:relative}
    .shot{position:absolute;display:block;filter:drop-shadow(0 30px 60px rgba(15,23,42,${dark ? ".55" : ".22"}))}
    .brand{display:flex;align-items:center;gap:12px;font-weight:650;letter-spacing:-.01em}
    .brand img{border-radius:22%}
    h1{font-weight:760;letter-spacing:-.035em;line-height:1.02;text-wrap:balance}
    h1 em{font-style:normal;background:${grad};-webkit-background-clip:text;color:transparent}
    .tag{position:absolute;font-size:12px;font-weight:600;letter-spacing:.02em;color:${sub};padding:4px 9px;border-radius:999px;background:${dark ? "rgba(255,255,255,.08)" : "rgba(255,255,255,.75)"};border:1px solid ${dark ? "rgba(255,255,255,.12)" : "rgba(15,23,42,.08)"}}`;
  // Emphasise the last few words of the headline with the brand gradient.
  const words = headline.split(" ");
  const cut = Math.max(1, words.length - (kind === "og" || kind === "x" ? 3 : 2));
  const h1 = `${words.slice(0, cut).join(" ")} <em>${words.slice(cut).join(" ")}</em>`;
  if (kind === "og" || kind === "x") {
    const k = W / 1200;
    return `<!doctype html><html><head><style>${common}
      .copy{position:absolute;left:${60 * k}px;top:${62 * k}px;width:${465 * k}px}
      .brand{font-size:${26 * k}px}.brand img{width:${44 * k}px;height:${44 * k}px}
      h1{font-size:${54 * k}px;margin-top:${34 * k}px}
      p{font-size:${19 * k}px;line-height:1.45;color:${sub};margin-top:${20 * k}px;width:${420 * k}px}
      .foot{position:absolute;left:${60 * k}px;bottom:${48 * k}px;display:flex;gap:${12 * k}px;align-items:center;font-size:${17 * k}px;font-weight:600;color:${sub}}
      .foot b{color:${ink};font-weight:650}
      .shot{left:${550 * k}px;top:${70 * k}px;width:${1010 * k}px}
      .tag{right:${18 * k}px;bottom:${14 * k}px}</style></head><body>
      <img class="shot" src="file://${img}">
      <div class="copy"><div class="brand"><img src="${ICON}">MergeCue</div><h1>${h1}</h1>
      <p>GitHub, GitLab and Bitbucket in your Mac menu bar. Claude Code or Codex does the fix. You approve what ships.</p></div>
      <div class="foot"><b>${domain}</b><span>&middot;</span><span>Free for one account</span></div>
      <span class="tag">Sample data</span></body></html>`;
  }
  // ph (1270x760) and square (1080x1080): headline on top, the window below, cropped by the bottom edge.
  const sq = kind === "square";
  const shotW = sq ? 1240 : 1180;
  return `<!doctype html><html><head><style>${common}
    .head{position:absolute;left:0;right:0;top:${sq ? 70 : 42}px;text-align:center}
    .brand{justify-content:center;font-size:${sq ? 24 : 20}px}.brand img{width:${sq ? 40 : 34}px;height:${sq ? 40 : 34}px}
    h1{font-size:${sq ? 68 : 54}px;margin:${sq ? 22 : 14}px auto 0;max-width:${sq ? 900 : 1150}px}
    .shot{left:50%;transform:translateX(-50%);top:${sq ? 330 : 190}px;width:${shotW}px}
    .tag{left:18px;bottom:14px}</style></head><body>
    <div class="head"><div class="brand"><img src="${ICON}">MergeCue</div><h1>${h1}</h1></div>
    <img class="shot" src="file://${img}"><span class="tag">Sample data</span></body></html>`;
}

async function render(kind, html, file) {
  const [W, H] = SIZES[kind];
  const page = join(work, `${file}.html`);
  writeFileSync(page, html);
  const p = await openPage(W, H, "light");
  await p.go(`file://${page}`);
  await sleep(300);
  const png2x = join(work, `${file}@2x.png`);
  writeFileSync(png2x, await p.shot());
  await p.close();
  return png2x;
}

const sips = (...a) => { const r = spawnSync("sips", a, { encoding: "utf8" }); if (r.status !== 0) throw new Error(r.stderr); };
const made = [];
for (const [file, kind, frame, scheme, headline] of OUTPUTS) {
  if (ogOnly && file !== "og-image") continue;
  const img = await captureFrame(frame, scheme);
  const png2x = await render(kind, template(kind, img, scheme, headline), file);
  const [W, H] = SIZES[kind];
  if (file === "og-image") {
    const dest = join(site, "assets/og-image.jpg");
    sips("-z", String(H), String(W), "-s", "format", "jpeg", "-s", "formatOptions", "86", png2x, "--out", dest);
    made.push(dest);
    if (ogOnly) continue;
  }
  const png = join(out, `${file}-${W}x${H}.png`);
  sips("-z", String(H), String(W), png2x, "--out", png);
  sips("-s", "format", "png", png2x, "--out", join(out, `${file}@2x.png`));
  made.push(png, join(out, `${file}@2x.png`));
}
if (!ogOnly) {
  // Transparent window frames (handy for designers) and the PH thumbnail / directory icons from the app icon.
  for (const [k, f] of Object.entries(frameFile)) { sips("-s", "format", "png", f, "--out", join(out, `hero-${k}-transparent@2x.png`)); made.push(join(out, `hero-${k}-transparent@2x.png`)); }
  const icon = join(repo, "Design/MergeCue-AppIcon.png");
  if (existsSync(icon)) for (const n of [240, 512, 1024]) { const d = join(out, `icon-${n}.png`); sips("-Z", String(n), icon, "--out", d); made.push(d); }
  // The press page's downloads (website/press/): transparent window frames, the icon and the menu bar glyphs.
  const press = join(site, "press");
  mkdirSync(press, { recursive: true });
  const PRESS = { "hero-inbox.png": "inbox-light", "hero-agent-working.png": "working-light", "hero-agent-working-dark.png": "working-dark",
    "hero-patch-review.png": "patch-light", "hero-approve.png": "approve-light" };
  mkdirSync(join(press, "thumbs"), { recursive: true });
  for (const [name, key] of Object.entries(PRESS)) if (frameFile[key]) {
    sips("-s", "format", "png", frameFile[key], "--out", join(press, name));
    sips("-Z", "920", frameFile[key], "--out", join(press, "thumbs", name)); // what the page shows; the link is full size
    made.push(join(press, name), join(press, "thumbs", name));
  }
  if (existsSync(icon)) for (const n of [512, 1024]) { const d = join(press, `icon-${n}.png`); sips("-Z", String(n), icon, "--out", d); made.push(d); }
  for (const g of ["menubar-glyph.svg", "menubar-glyph-alert.svg"]) { const src = join(repo, "Design", g); if (existsSync(src)) { writeFileSync(join(press, g), readFileSync(src)); made.push(join(press, g)); } }
}
made.forEach((f) => console.log(f));
ws.close(); chrome.kill(); server.close();
setTimeout(() => { rmSync(profile, { recursive: true, force: true }); rmSync(work, { recursive: true, force: true }); process.exit(0); }, 400);
