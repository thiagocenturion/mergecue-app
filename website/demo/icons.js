// Hero demo glyphs: hand-drawn look-alikes of the SF Symbols the app uses (regular weight, 24 x 24 grid), the
// provider and agent marks the app draws (Simple Icons path data, CC0, as in BrandMarks.swift) and the preview
// avatars (the same 5 x 5 mirrored pattern PreviewAvatarLoader draws for a seed). No icon fonts, no requests.
(function () {
  "use strict";

  var S = function (body, w) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="' + (w || 1.75) + '" stroke-linecap="round" stroke-linejoin="round">' + body + "</svg>";
  };
  var F = function (body) { return '<svg viewBox="0 0 24 24" fill="currentColor">' + body + "</svg>"; };
  // A filled shape with cut-outs drawn as a mask (cut-outs show what is behind, like the real symbols).
  var M = function (id, shape, cut) {
    return '<svg viewBox="0 0 24 24"><defs><mask id="m-' + id + '" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24"><rect width="24" height="24" fill="#fff"/>' + cut +
      '</mask></defs><g mask="url(#m-' + id + ')" fill="currentColor">' + shape + "</g></svg>";
  };

  // Four-point sparkle with concave sides, centred on (cx, cy), radius r.
  function star(cx, cy, r) {
    var k = r * 0.2;
    return "M" + cx + " " + (cy - r) + "C" + (cx + k) + " " + (cy - k) + " " + (cx + k) + " " + (cy - k) + " " + (cx + r) + " " + cy +
      "C" + (cx + k) + " " + (cy + k) + " " + (cx + k) + " " + (cy + k) + " " + cx + " " + (cy + r) +
      "C" + (cx - k) + " " + (cy + k) + " " + (cx - k) + " " + (cy + k) + " " + (cx - r) + " " + cy +
      "C" + (cx - k) + " " + (cy - k) + " " + (cx - k) + " " + (cy - k) + " " + cx + " " + (cy - r) + "Z";
  }
  // Gear outline: n rounded teeth between radius r0 and r1.
  function gear(n, r0, r1) {
    var d = "", step = Math.PI * 2 / n;
    for (var i = 0; i < n; i++) {
      var a = i * step - Math.PI / 2, t = step * 0.2, u = step * 0.3;
      var p = function (r, ang) { return (12 + r * Math.cos(ang)).toFixed(2) + " " + (12 + r * Math.sin(ang)).toFixed(2); };
      d += (i ? "L" : "M") + p(r0, a - u) + "L" + p(r1, a - t) + "A" + r1 + " " + r1 + " 0 0 1 " + p(r1, a + t) + "L" + p(r0, a + u) +
        "A" + r0 + " " + r0 + " 0 0 1 " + p(r0, a + step - u);
    }
    return d + "Z";
  }
  var docPath = "M7.2 3.2h6.3l5.3 5.3v10.3a2 2 0 0 1-2 2H7.2a2 2 0 0 1-2-2V5.2a2 2 0 0 1 2-2z";
  var foldPath = "M13.3 3.4v3.6a1.6 1.6 0 0 0 1.6 1.6h3.7";

  var I = {
    tray: S('<path d="M3.6 13.2 6.1 6.3a2 2 0 0 1 1.9-1.4h8a2 2 0 0 1 1.9 1.4l2.5 6.9v4.6a2.6 2.6 0 0 1-2.6 2.6H6.2a2.6 2.6 0 0 1-2.6-2.6z"/><path d="M3.8 13.1h4.6c.6 0 .9.4 1.1.9.4 1 1.3 1.6 2.5 1.6s2.1-.6 2.5-1.6c.2-.5.5-.9 1.1-.9h4.6"/>'),
    trayFill: M("trayf", '<path d="M3 13 5.7 5.9A2.4 2.4 0 0 1 8 4.3h8a2.4 2.4 0 0 1 2.3 1.6L21 13v4.8a2.9 2.9 0 0 1-2.9 2.9H5.9A2.9 2.9 0 0 1 3 17.8z"/>',
      '<path d="M4.8 13.4h3.6c.6 0 .9.4 1.1.9.4 1 1.3 1.6 2.5 1.6s2.1-.6 2.5-1.6c.2-.5.5-.9 1.1-.9h3.6" fill="none" stroke="#000" stroke-width="1.6"/><path d="M5 12 7.2 6.6c.2-.5.5-.7 1-.7h7.6c.5 0 .8.2 1 .7L19 12z" fill="#000"/>'),
    reviews: S('<path d="M6.4 4h11.2A2.9 2.9 0 0 1 20.5 6.9v7.4a2.9 2.9 0 0 1-2.9 2.9h-6l-3.9 3.3c-.4.3-.8.1-.8-.4v-2.9h-.5a2.9 2.9 0 0 1-2.9-2.9V6.9A2.9 2.9 0 0 1 6.4 4z"/><path d="m8.6 10.7 2.4 2.5 4.5-5.4"/>'),
    pull: S('<path d="M9 20.2V7.5"/><path d="M9 12.6c.4 2.6 2.2 4 5.4 5"/>') .replace("</svg>", '<path d="M9 3.4 11.7 7.6H6.3z" fill="currentColor" stroke-width="1"/></svg>'),
    tasks: M("tasks", '<circle cx="6.2" cy="7.4" r="3.1"/><circle cx="6.2" cy="16.6" r="3.1"/><rect x="11.4" y="6.5" width="9.2" height="1.8" rx=".9"/><rect x="11.4" y="15.7" width="9.2" height="1.8" rx=".9"/>',
      '<path d="m4.7 7.5 1.1 1.1 2-2.3M4.7 16.7l1.1 1.1 2-2.3" fill="none" stroke="#000" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/>'),
    rules: S('<path d="m9.4 9.4 9.9 9.9"/>', 2.1).replace("</svg>", '<path d="' + star(16.6, 4.6, 2.9) + star(5.6, 12.6, 2.3) + star(8.3, 16.3, 1.6) + '" fill="currentColor" stroke="none"/></svg>'),
    gear: S('<path d="' + gear(8, 7.3, 9.3) + '"/><circle cx="12" cy="12" r="2.9"/>', 1.6),
    sync: S('<path d="M5.4 12.2a6.8 6.8 0 0 1 12.2-4.1"/><path d="M18.6 11.8a6.8 6.8 0 0 1-12.2 4.1"/>').replace("</svg>", '<path d="m15.6 9.6 4.1.1-.2-4.1zM8.4 14.4l-4.1-.1.2 4.1z" fill="currentColor" stroke="currentColor" stroke-width="1" stroke-linejoin="round"/></svg>'),
    eyeWarn: S('<path d="M2.4 11.5S6 5.4 12 5.4c4.2 0 7.2 3 8.6 5"/><path d="M2.4 11.5s3.6 6.1 9.6 6.1c.8 0 1.6-.1 2.3-.3"/><circle cx="11.6" cy="11.5" r="2.6"/>', 1.9).replace("</svg>", '<path d="M18.4 12.6c.4-.7 1.3-.7 1.7 0l3.3 6c.4.7-.1 1.5-.9 1.5h-6.5c-.8 0-1.3-.8-.9-1.5z" fill="currentColor"/><path d="M19.25 15v2" stroke="#fff" stroke-width="1.3" stroke-linecap="round"/><circle cx="19.25" cy="18.6" r=".7" fill="#fff"/></svg>'),
    sidebar: S('<rect x="2.6" y="4.6" width="18.8" height="14.8" rx="3"/><path d="M9.2 4.8v14.4"/><path d="M5 8.2h1.8M5 10.8h1.8M5 13.4h1.8" stroke-width="1.3"/>', 1.6),
    help: S('<circle cx="12" cy="12" r="9.1"/><path d="M9.3 9.6c.1-1.5 1.2-2.4 2.8-2.4 1.6 0 2.7.9 2.7 2.2 0 1.9-2.7 2.1-2.7 4.1"/>', 1.6).replace("</svg>", '<circle cx="12.1" cy="16.6" r="1.05" fill="currentColor" stroke="none"/></svg>'),
    search: S('<circle cx="10.4" cy="10.4" r="6.4"/><path d="m15.1 15.1 5 5" stroke-width="2.2"/>'),
    filter: S('<path d="M4 7.3h16M6.9 12h10.2M9.7 16.7h4.6"/>', 1.8),
    chevD: S('<path d="m5.8 9 6.2 6.1L18.2 9"/>', 2),
    chevU: S('<path d="m5.8 15 6.2-6.1 6.2 6.1"/>', 2),
    chevR: S('<path d="m9 5.8 6.1 6.2L9 18.2"/>', 2),
    chevL: S('<path d="m15 5.8-6.1 6.2 6.1 6.2"/>', 2),
    open: S('<rect x="4.4" y="4.4" width="15.2" height="15.2" rx="3.4"/><path d="m9.4 14.6 5.4-5.4M10.3 9h4.7v4.7"/>', 1.6),
    dots: F('<circle cx="5.6" cy="12" r="1.75"/><circle cx="12" cy="12" r="1.75"/><circle cx="18.4" cy="12" r="1.75"/>'),
    x: S('<path d="m6.3 6.3 11.4 11.4M17.7 6.3 6.3 17.7"/>', 1.8),
    sparkle: F('<path d="' + star(12, 12, 9.2) + '"/>'),
    sparkles: F('<path d="' + star(13.8, 14.2, 7.4) + star(6.2, 7.2, 3.6) + star(13.4, 3.6, 2.3) + '"/>'),
    check: S('<path d="m5.2 12.6 4.4 4.5 9.2-10.4"/>', 2.4),
    checkThin: S('<path d="m6.4 12.6 3.7 3.9 7.6-8.9"/>', 1.6),
    checkCircle: S('<circle cx="12" cy="12" r="8.8"/><path d="m8.2 12.4 2.7 2.8 5-5.9"/>', 1.6),
    checkCircleFill: M("ccf", '<circle cx="12" cy="12" r="9.6"/>', '<path d="m7.8 12.3 2.9 3 5.6-6.4" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'),
    bang: M("bang", '<circle cx="12" cy="12" r="10"/>', '<path d="M12 6.4v7" stroke="#000" stroke-width="2.4" stroke-linecap="round"/><circle cx="12" cy="17.1" r="1.45" fill="#000"/>'),
    bangOutline: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 7.4v5.4" stroke-width="2.2"/>', 1.9).replace("</svg>", '<circle cx="12" cy="16.4" r="1.25" fill="currentColor"/></svg>'),
    xmarkFill: M("xmf", '<circle cx="12" cy="12" r="10"/>', '<path d="m8.3 8.3 7.4 7.4M15.7 8.3l-7.4 7.4" stroke="#000" stroke-width="2.3" stroke-linecap="round"/>'),
    xmarkCircleFill: M("xcf", '<circle cx="12" cy="12" r="9.6"/>', '<path d="m8.6 8.6 6.8 6.8M15.4 8.6l-6.8 6.8" stroke="#000" stroke-width="2" stroke-linecap="round"/>'),
    xOctagon: S('<path d="M8.6 3.6h6.8l5 5v6.8l-5 5H8.6l-5-5V8.6z"/><path d="m9.1 9.1 5.8 5.8M14.9 9.1l-5.8 5.8"/>', 1.6),
    bubble: S('<path d="M6.6 4.6h10.8a3.3 3.3 0 0 1 3.3 3.3v5.8a3.3 3.3 0 0 1-3.3 3.3h-6.1l-3.6 3.1c-.4.3-.9.1-.9-.4v-2.7h-.2a3.3 3.3 0 0 1-3.3-3.3V7.9a3.3 3.3 0 0 1 3.3-3.3z"/>', 1.6),
    bubbleFill: F('<path d="M6.4 4.4h11.2a3.2 3.2 0 0 1 3.2 3.2v6.2a3.2 3.2 0 0 1-3.2 3.2h-5.8l-3.9 3.3c-.5.4-1.1.1-1.1-.5v-2.8h-.4a3.2 3.2 0 0 1-3.2-3.2V7.6a3.2 3.2 0 0 1 3.2-3.2z"/>').replace("</svg>", '<path d="M8 9.3h8M8 12.3h5.4" stroke="#fff" stroke-width="1.5" stroke-linecap="round"/></svg>'),
    doc: S('<path d="' + docPath + '"/><path d="' + foldPath + '"/>', 1.6),
    docText: S('<path d="' + docPath + '"/><path d="' + foldPath + '"/><path d="M8.8 13.2h6.4M8.8 16.4h6.4"/>', 1.6),
    docSearch: S('<path d="M10.6 20.6H7.2a2 2 0 0 1-2-2V5.4a2 2 0 0 1 2-2h9.4a2 2 0 0 1 2 2v6.2"/><path d="M8.6 7.6h6.6M8.6 10.6h6.6"/><circle cx="15.6" cy="16.4" r="2.9"/><path d="m17.8 18.6 2.4 2.4"/>', 1.6),
    copy: S('<path d="M9.6 6.8V5.4a2 2 0 0 1 2-2h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2h-1.2"/><path d="M16 3.6v2.8a1.3 1.3 0 0 0 1.3 1.3h2.9"/><path d="M5.6 6.9h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2H5.6a2 2 0 0 1-2-2V8.9a2 2 0 0 1 2-2z"/><path d="M10 7.1v2.8a1.3 1.3 0 0 0 1.3 1.3h2.9"/>', 1.6),
    plusminus: S('<path d="M12 4.6v8.8M7.6 9h8.8M7.6 18.6h8.8"/>', 1.7),
    branch: S('<path d="M12 20.4v-6.5c0-1.2-.4-2-1.2-2.8L6.4 6.6"/><path d="M12 13.9c0-1.2.4-2 1.2-2.8l4.4-4.5"/>', 1.7).replace("</svg>", '<path d="M4.4 4.4h5L4.4 9.4zM19.6 4.4h-5l5 5z" fill="currentColor" stroke="currentColor" stroke-width=".8" stroke-linejoin="round"/></svg>'),
    cylinder: S('<ellipse cx="12" cy="6.4" rx="6.6" ry="2.8"/><path d="M5.4 6.4v11.2c0 1.5 3 2.8 6.6 2.8s6.6-1.3 6.6-2.8V6.4M5.4 12c0 1.5 3 2.8 6.6 2.8s6.6-1.3 6.6-2.8"/>', 1.6),
    quoteList: F('<path d="M4.1 6.6c0-1.6 1-2.6 2.5-2.7l.1 1c-.7.1-1 .5-1.1 1.1h.2c.7 0 1.2.5 1.2 1.2S6.5 8.5 5.7 8.5c-1 0-1.6-.7-1.6-1.9zm3.7 0c0-1.6 1-2.6 2.5-2.7l.1 1c-.7.1-1 .5-1.1 1.1h.2c.7 0 1.2.5 1.2 1.2s-.5 1.3-1.3 1.3c-1 0-1.6-.7-1.6-1.9z"/>').replace("</svg>", '<path d="M13.4 5.2h6.6M13.4 8.4h6.6M4.2 12.8h15.8M4.2 17h15.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>'),
    arrowR: S('<path d="M4.4 12h14.6M13.2 5.8l6.2 6.2-6.2 6.2"/>', 1.9),
    info: S('<circle cx="12" cy="12" r="8.8"/><path d="M10.3 10.8H12v5.6M10.1 16.4h3.8"/>', 1.5).replace("</svg>", '<circle cx="11.9" cy="7.9" r="1.1" fill="currentColor"/></svg>'),
    clock: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4H8.2"/>', 1.8),
    refresh: S('<path d="M18.6 12.6a6.7 6.7 0 1 1-2-5.4"/><path d="M15 3.6l2.8 3.6-3.6 2.6"/>', 1.7),
    bell: S('<path d="M12 3.6c-3.2 0-5.3 2.5-5.3 5.6v3.7c0 .9-.4 1.7-1 2.3l-.9 1c-.5.6-.1 1.4.6 1.4h13.2c.7 0 1.1-.8.6-1.4l-.9-1c-.6-.6-1-1.4-1-2.3V9.2c0-3.1-2.1-5.6-5.3-5.6z"/><path d="M9.6 17.8a2.4 2.4 0 0 0 4.8 0"/>', 1.6),
    warnFill: M("wf", '<path d="M10.2 3.9c.8-1.4 2.8-1.4 3.6 0l7.6 13.3c.8 1.4-.2 3.1-1.8 3.1H4.4c-1.6 0-2.6-1.7-1.8-3.1z"/>', '<path d="M12 8.4v5.4" stroke="#000" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="16.9" r="1.3" fill="#000"/>'),
    book: S('<path d="M12 6.4c-1.8-1.3-4.3-1.9-8.4-1.6v13.4c4.1-.3 6.6.3 8.4 1.6 1.8-1.3 4.3-1.9 8.4-1.6V4.8c-4.1-.3-6.6.3-8.4 1.6zM12 6.4v13.4"/>', 1.6),
    flask: S('<path d="M9.4 3.6h5.2M10.4 3.8v5.1L5 18.4c-.6 1 .1 2.2 1.3 2.2h11.4c1.2 0 1.9-1.2 1.3-2.2l-5.4-9.5V3.8"/><path d="M7.4 14.4h9.2"/>', 1.6),
    trash: S('<path d="M4.4 6.4h15.2M9.6 6.2V4.6c0-.6.4-1 1-1h2.8c.6 0 1 .4 1 1v1.6M6.2 6.6l.9 12.4c.1 1 .9 1.7 1.9 1.7h6c1 0 1.8-.7 1.9-1.7l.9-12.4M10 10v7.4M14 10v7.4"/>', 1.6),
    share: S('<path d="M12 14.4V3.8M8.6 7l3.4-3.4L15.4 7"/><path d="M8.4 10.4H7.2a2 2 0 0 0-2 2v6.2a2 2 0 0 0 2 2h9.6a2 2 0 0 0 2-2v-6.2a2 2 0 0 0-2-2h-1.2"/>', 1.6),
    listRect: S('<rect x="3.4" y="4.6" width="17.2" height="14.8" rx="2.6"/><path d="M7 9.2h.4M10 9.2h7M7 12.4h.4M10 12.4h7M7 15.6h.4M10 15.6h7"/>', 1.5),
    uturn: S('<path d="M8.8 14.6 4.2 10l4.6-4.6"/><path d="M4.4 10h9.4a5 5 0 0 1 0 10h-3"/>', 2),
    pencil: S('<path d="M5 19.2 6 15.6 17.2 4.4l2.4 2.4L8.4 18z"/>', 1.7),
    replyFill: F('<path d="M10.2 5.2c.5-.5 1.4-.1 1.4.6V8.6c5.4.2 8.8 3.6 9.2 9.6 0 .6-.7.8-1 .3-1.6-2.8-4.2-4.2-8.2-4.3v2.9c0 .7-.9 1.1-1.4.6L3.6 11.9c-.4-.4-.4-1 0-1.4z"/>'),
    replyOutline: S('<path d="M10.6 5.6 4 11.2l6.6 5.6v-3.3c4.2 0 7 1.4 8.8 4.6-.4-5.6-3.6-9-8.8-9.3z"/>', 1.7),
    bubbles: S('<path d="M4.6 3.8h8.6a2.6 2.6 0 0 1 2.6 2.6v4.6a2.6 2.6 0 0 1-2.6 2.6H8.6l-2.9 2.4v-2.4H4.6A2.6 2.6 0 0 1 2 11V6.4a2.6 2.6 0 0 1 2.6-2.6z"/><path d="M15.8 8.2h3.6A2.6 2.6 0 0 1 22 10.8v4.6a2.6 2.6 0 0 1-2.6 2.6h-1v2.4l-2.9-2.4h-4.2A2.6 2.6 0 0 1 8.8 15.4v-1.8"/>', 1.6),
    arrowLeftRight: S('<path d="M4 12h16"/>'),
    number: S('<path d="M9.4 4.4 7.8 19.6M16.2 4.4l-1.6 15.2M4.8 9h14.8M4.2 15h14.8"/>', 1.6),
    timer: S('<circle cx="12" cy="13" r="7.6"/><path d="M12 13V9.2M10 3.4h4"/>', 1.6),
    shield: S('<path d="M12 3.6 5.4 6v5.2c0 4.2 2.8 7.6 6.6 9.2 3.8-1.6 6.6-5 6.6-9.2V6z"/><path d="M12 8.6v4.2"/>', 1.6).replace("</svg>", '<circle cx="12" cy="15.4" r="1" fill="currentColor"/></svg>'),
    exclaim: F('<rect x="10.4" y="3.2" width="3.2" height="12.6" rx="1.6"/><circle cx="12" cy="19.6" r="1.9"/>'),
    plus: S('<path d="M12 5v14M5 12h14"/>', 1.8),
    spinner: (function () {
      var s = "";
      for (var i = 0; i < 8; i++) {
        var a = i * Math.PI / 4 - Math.PI / 2, x1 = 12 + 4.6 * Math.cos(a), y1 = 12 + 4.6 * Math.sin(a), x2 = 12 + 9 * Math.cos(a), y2 = 12 + 9 * Math.sin(a);
        s += '<path d="M' + x1.toFixed(2) + " " + y1.toFixed(2) + "L" + x2.toFixed(2) + " " + y2.toFixed(2) + '" opacity="' + [0.35, 0.42, 0.5, 0.6, 0.72, 0.85, 1, 0.3][i] + '"/>';
      }
      return S(s, 2.2);
    })()
  };

  // Brand marks (Simple Icons, CC0; same data as BrandMarks.swift).
  var B = { "github": "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12", "gitlab": "m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z", "bitbucket": "M.778 1.213a.768.768 0 00-.768.892l3.263 19.81c.084.5.515.868 1.022.873H19.95a.772.772 0 00.77-.646l3.27-20.03a.768.768 0 00-.768-.891zM14.52 15.53H9.522L8.17 8.466h7.561z", "claude": "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z", "openAI": "M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z" };
  function mark(name, fill, size) {
    return '<svg class="mk" viewBox="0 0 24 24"' + (size ? ' width="' + size + '" height="' + size + '"' : "") + '><path fill="' + fill + '" d="' + B[name] + '"/></svg>';
  }
  var GL = '<linearGradient id="g-gl" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#FCA326"/><stop offset=".5" stop-color="#FC6D26"/><stop offset="1" stop-color="#E24329"/></linearGradient>';
  var BB = '<linearGradient id="g-bb" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2684FF"/><stop offset="1" stop-color="#0052CC"/></linearGradient>';
  var BBC = '<linearGradient id="g-bbc" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2F8BFF"/><stop offset="1" stop-color="#0B5FD9"/></linearGradient>';
  var Mk = {
    // Plain glyphs in brand colour (ProviderGlyph).
    gh: '<svg class="mk" viewBox="0 0 24 24"><path fill="var(--t1)" d="' + B.github + '"/></svg>',
    gl: '<svg class="mk" viewBox="0 0 24 24"><defs>' + GL + '</defs><path fill="url(#g-gl)" d="' + B.gitlab + '"/></svg>',
    bb: '<svg class="mk" viewBox="0 0 24 24"><defs>' + BB + '</defs><path fill="url(#g-bb)" d="' + B.bitbucket + '"/></svg>',
    // Circle badges (ProviderBadge .circle).
    ghC: '<svg class="mk" viewBox="0 0 24 24"><path fill="var(--t1)" d="' + B.github + '"/></svg>',
    glC: '<svg class="mk" viewBox="0 0 40 40"><defs>' + GL + '</defs><circle cx="20" cy="20" r="19.5" fill="var(--raised)" stroke="var(--line)"/><g transform="translate(8.4 8.4) scale(.9667)"><path fill="url(#g-gl)" d="' + B.gitlab + '"/></g></svg>',
    bbC: '<svg class="mk" viewBox="0 0 40 40"><defs>' + BBC + '</defs><circle cx="20" cy="20" r="20" fill="url(#g-bbc)"/><g transform="translate(10 10) scale(.8333)"><path fill="#fff" d="' + B.bitbucket + '"/></g></svg>',
    claude: mark("claude", "#D97757"),
    claudeW: mark("claude", "#fff"),
    codex: mark("openAI", "var(--t1)"),
    codexW: mark("openAI", "#fff")
  };

  // Preview avatars: FNV-1a of the seed, hue from the hash, a 5 x 5 mirrored pattern on a pale ground.
  function hsb(h, s, v) {
    var hh = h * 6, c = v * s, x = c * (1 - Math.abs((hh % 2) - 1)), m = v - c, i = Math.floor(hh) % 6;
    var rgb = [[c, x, 0], [x, c, 0], [0, c, x], [0, x, c], [x, 0, c], [c, 0, x]][i];
    return "rgb(" + rgb.map(function (n) { return Math.round((n + m) * 255); }).join(",") + ")";
  }
  var avCache = {};
  function avatar(seed) {
    if (avCache[seed]) return avCache[seed];
    var hash = 0xcbf29ce484222325n, prime = 0x100000001b3n, mask = 0xffffffffffffffffn;
    for (var i = 0; i < seed.length; i++) {
      var code = seed.charCodeAt(i);
      var bytes = code < 0x80 ? [code] : [0xc0 | (code >> 6), 0x80 | (code & 63)];
      bytes.forEach(function (b) { hash = ((hash ^ BigInt(b)) * prime) & mask; });
    }
    var hue = Number(hash % 360n) / 360, bits = hash >> 9n, cells = "";
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 3; col++) {
        if (bits & 1n) {
          [col, 4 - col].filter(function (v, k, a) { return a.indexOf(v) === k; }).forEach(function (x) {
            cells += '<rect x="' + (10 + x * 20) + '" y="' + (90 - row * 20) + '" width="20" height="20"/>';
          });
        }
        bits >>= 1n;
      }
    }
    var svg = '<svg class="av" viewBox="0 0 120 120"><rect width="120" height="120" fill="' + hsb(hue, 0.18, 0.96) + '"/><g fill="' + hsb(hue, 0.55, 0.72) + '" shape-rendering="crispEdges">' + cells + "</g></svg>";
    avCache[seed] = svg;
    return svg;
  }

  window.MCDemoIcons = { I: I, Mk: Mk, avatar: avatar, star: star };
})();
