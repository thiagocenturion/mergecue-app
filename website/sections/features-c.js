/* Owned by the features-c section agent: rows 8-10 of "How it works".
   8 Review with AI (findings come back as draft inline comments, D101), 9 Fix all feedback (one task, one reply sheet,
   D99), 10 Red CI, explained (log excerpt classified, Investigate with AI, D100 B9). Each stage is a 600 x 600 pt
   canvas of the app's own components at 1:1, scaled down only when its column is narrower. Every loop rotates through
   its use cases (Harborline sample data, fictional).

   Debug seek (for headless checks): ?features-c=<row>:<case>:<ms|still>, e.g. ?features-c=red-ci:2:9000 freezes the
   red-ci scene of case 2 at 9 s (waits are skipped, the cursor jumps). Rows: review-ai, fix-all, red-ci. */
(function () {
  "use strict";
  if (!window.MC) return;
  var MC = window.MC;

  /* ---------- Glyphs: copied from website/demo/icons.js (SF Symbol look-alikes, Simple Icons brand marks) ---------- */
  var S = function (body, w) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="' + (w || 1.75) + '" stroke-linecap="round" stroke-linejoin="round">' + body + "</svg>";
  };
  var F = function (body) { return '<svg viewBox="0 0 24 24" fill="currentColor">' + body + "</svg>"; };
  var M = function (id, shape, cut) {
    return '<svg viewBox="0 0 24 24"><defs><mask id="fcm-' + id + '" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24"><rect width="24" height="24" fill="#fff"/>' + cut +
      '</mask></defs><g mask="url(#fcm-' + id + ')" fill="currentColor">' + shape + "</g></svg>";
  };
  function star(cx, cy, r) {
    var k = r * 0.2;
    return "M" + cx + " " + (cy - r) + "C" + (cx + k) + " " + (cy - k) + " " + (cx + k) + " " + (cy - k) + " " + (cx + r) + " " + cy +
      "C" + (cx + k) + " " + (cy + k) + " " + (cx + k) + " " + (cy + k) + " " + cx + " " + (cy + r) +
      "C" + (cx - k) + " " + (cy + k) + " " + (cx - k) + " " + (cy + k) + " " + (cx - r) + " " + cy +
      "C" + (cx - k) + " " + (cy - k) + " " + (cx - k) + " " + (cy - k) + " " + cx + " " + (cy - r) + "Z";
  }
  var docPath = "M7.2 3.2h6.3l5.3 5.3v10.3a2 2 0 0 1-2 2H7.2a2 2 0 0 1-2-2V5.2a2 2 0 0 1 2-2z";
  var foldPath = "M13.3 3.4v3.6a1.6 1.6 0 0 0 1.6 1.6h3.7";
  var I = {
    sparkle: F('<path d="' + star(12, 12, 9.2) + '"/>'),
    chevD: S('<path d="m5.8 9 6.2 6.1L18.2 9"/>', 2),
    check: S('<path d="m5.2 12.6 4.4 4.5 9.2-10.4"/>', 2.4),
    checkCircleFill: M("ccf", '<circle cx="12" cy="12" r="9.6"/>', '<path d="m7.8 12.3 2.9 3 5.6-6.4" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'),
    xmarkCircleFill: M("xcf", '<circle cx="12" cy="12" r="9.6"/>', '<path d="m8.6 8.6 6.8 6.8M15.4 8.6l-6.8 6.8" stroke="#000" stroke-width="2" stroke-linecap="round"/>'),
    xOctagon: S('<path d="M8.6 3.6h6.8l5 5v6.8l-5 5H8.6l-5-5V8.6z"/><path d="m9.1 9.1 5.8 5.8M14.9 9.1l-5.8 5.8"/>', 1.6),
    bangOctagon: S('<path d="M8.6 3.6h6.8l5 5v6.8l-5 5H8.6l-5-5V8.6z"/><path d="M12 7.6v5.2" stroke-width="2"/>', 1.7).replace("</svg>", '<circle cx="12" cy="16.2" r="1.15" fill="currentColor"/></svg>'),
    trash: S('<path d="M4.4 6.4h15.2M9.6 6.2V4.6c0-.6.4-1 1-1h2.8c.6 0 1 .4 1 1v1.6M6.2 6.6l.9 12.4c.1 1 .9 1.7 1.9 1.7h6c1 0 1.8-.7 1.9-1.7l.9-12.4M10 10v7.4M14 10v7.4"/>', 1.6),
    doc: S('<path d="' + docPath + '"/><path d="' + foldPath + '"/>', 1.6),
    open: S('<rect x="4.4" y="4.4" width="15.2" height="15.2" rx="3.4"/><path d="m9.4 14.6 5.4-5.4M10.3 9h4.7v4.7"/>', 1.6),
    clock: S('<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4H8.2"/>', 1.8),
    number: S('<path d="M9.4 4.4 7.8 19.6M16.2 4.4l-1.6 15.2M4.8 9h14.8M4.2 15h14.8"/>', 1.6),
    timer: S('<circle cx="12" cy="13" r="7.6"/><path d="M12 13V9.2M10 3.4h4"/>', 1.6),
    arrowR: S('<path d="M4.4 12h14.6M13.2 5.8l6.2 6.2-6.2 6.2"/>', 1.9),
    flask: S('<path d="M9.4 3.6h5.2M10.4 3.8v5.1L5 18.4c-.6 1 .1 2.2 1.3 2.2h11.4c1.2 0 1.9-1.2 1.3-2.2l-5.4-9.5V3.8"/><path d="M7.4 14.4h9.2"/>', 1.6),
    bubbles: S('<path d="M4.6 3.8h8.6a2.6 2.6 0 0 1 2.6 2.6v4.6a2.6 2.6 0 0 1-2.6 2.6H8.6l-2.9 2.4v-2.4H4.6A2.6 2.6 0 0 1 2 11V6.4a2.6 2.6 0 0 1 2.6-2.6z"/><path d="M15.8 8.2h3.6A2.6 2.6 0 0 1 22 10.8v4.6a2.6 2.6 0 0 1-2.6 2.6h-1v2.4l-2.9-2.4h-4.2A2.6 2.6 0 0 1 8.8 15.4v-1.8"/>', 1.6),
    bubble: S('<path d="M6.6 4.6h10.8a3.3 3.3 0 0 1 3.3 3.3v5.8a3.3 3.3 0 0 1-3.3 3.3h-6.1l-3.6 3.1c-.4.3-.9.1-.9-.4v-2.7h-.2a3.3 3.3 0 0 1-3.3-3.3V7.9a3.3 3.3 0 0 1 3.3-3.3z"/>', 1.6),
    docSearch: S('<path d="M10.6 20.6H7.2a2 2 0 0 1-2-2V5.4a2 2 0 0 1 2-2h9.4a2 2 0 0 1 2 2v6.2"/><path d="M8.6 7.6h6.6M8.6 10.6h6.6"/><circle cx="15.6" cy="16.4" r="2.9"/><path d="m17.8 18.6 2.4 2.4"/>', 1.6),
    shield: S('<path d="M12 3.6 5.4 6v5.2c0 4.2 2.8 7.6 6.6 9.2 3.8-1.6 6.6-5 6.6-9.2V6z"/><path d="M12 8.6v4.2"/>', 1.6).replace("</svg>", '<circle cx="12" cy="15.4" r="1" fill="currentColor"/></svg>'),
    // Drawn here in the same style: pencil, lightbulb, questionmark.bubble, wand.and.stars, eye, scissors,
    // person.fill.questionmark, minus.circle, info.circle.
    copy: S('<path d="M9.6 6.8V5.4a2 2 0 0 1 2-2h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2h-1.2"/><path d="M16 3.6v2.8a1.3 1.3 0 0 0 1.3 1.3h2.9"/><path d="M5.6 6.9h4.6l4.2 4.2v8.6a2 2 0 0 1-2 2H5.6a2 2 0 0 1-2-2V8.9a2 2 0 0 1 2-2z"/><path d="M10 7.1v2.8a1.3 1.3 0 0 0 1.3 1.3h2.9"/>', 1.6),
    pencil: S('<path d="M15.6 4.8a2 2 0 0 1 2.8 0l.8.8a2 2 0 0 1 0 2.8L9 18.6l-4.2 1 1-4.2z"/><path d="m14 6.4 3.6 3.6"/>', 1.6),
    bulb: S('<path d="M12 3.4a6 6 0 0 0-3.6 10.8c.7.6 1.1 1.3 1.1 2.1v.6h5v-.6c0-.8.4-1.5 1.1-2.1A6 6 0 0 0 12 3.4z"/><path d="M9.8 19.8h4.4"/>', 1.6),
    qbubble: S('<path d="M6.6 4.6h10.8a3.3 3.3 0 0 1 3.3 3.3v5.8a3.3 3.3 0 0 1-3.3 3.3h-6.1l-3.6 3.1c-.4.3-.9.1-.9-.4v-2.7h-.2a3.3 3.3 0 0 1-3.3-3.3V7.9a3.3 3.3 0 0 1 3.3-3.3z"/><path d="M10.2 8.9a1.9 1.9 0 1 1 2.6 1.8c-.5.2-.8.6-.8 1.1v.4"/>', 1.6).replace("</svg>", '<circle cx="12" cy="14.3" r=".95" fill="currentColor"/></svg>'),
    wand: S('<path d="m4.4 19.6 10.8-10.8"/><path d="m13.6 7.2 2.8 2.8"/>', 2).replace("</svg>", '<path d="' + star(18.2, 4.8, 2.6) + star(9.4, 5.6, 1.9) + star(18.6, 13.6, 1.7) + '" fill="currentColor" stroke="none"/></svg>'),
    eye: S('<path d="M2.6 12S6 6 12 6s9.4 6 9.4 6-3.4 6-9.4 6-9.4-6-9.4-6z"/><circle cx="12" cy="12" r="2.8"/>', 1.7),
    scissors: S('<circle cx="6.4" cy="6.6" r="2.6"/><circle cx="6.4" cy="17.4" r="2.6"/><path d="M8.6 8 19.6 17.8M8.6 16 19.6 6.2"/>', 1.6),
    personQ: F('<circle cx="9" cy="7.6" r="3.6"/><path d="M2.4 19.2c0-3.6 3-6.2 6.6-6.2s6.6 2.6 6.6 6.2c0 .5-.4.8-.9.8H3.3c-.5 0-.9-.3-.9-.8z"/>').replace("</svg>", '<path d="M16.4 6.4a2.1 2.1 0 1 1 2.8 2c-.5.2-.8.6-.8 1.1v.5" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/><circle cx="18.4" cy="12.6" r=".95"/></svg>'),
    minusCircle: S('<circle cx="12" cy="12" r="8.8"/><path d="M8 12h8"/>', 1.6),
    info: S('<circle cx="12" cy="12" r="8.8"/><path d="M10.3 10.8H12v5.6M10.1 16.4h3.8"/>', 1.5).replace("</svg>", '<circle cx="11.9" cy="7.9" r="1.1" fill="currentColor"/></svg>'),
    hand: S('<path d="M8.4 12.2V5.6a1.3 1.3 0 0 1 2.6 0v5.6M11 11V4.4a1.3 1.3 0 0 1 2.6 0V11M13.6 11.2V5.6a1.3 1.3 0 0 1 2.6 0v7.2M16.2 9.4a1.3 1.3 0 0 1 2.6 0v4.4c0 3.8-2.6 6.6-6.4 6.6-2.4 0-3.9-1-5.2-2.8L4.6 13.8a1.3 1.3 0 0 1 2-1.6l1.8 2"/>', 1.5),
    spinner: (function () {
      var s = "";
      for (var i = 0; i < 8; i++) {
        var a = i * Math.PI / 4 - Math.PI / 2, x1 = 12 + 4.6 * Math.cos(a), y1 = 12 + 4.6 * Math.sin(a), x2 = 12 + 9 * Math.cos(a), y2 = 12 + 9 * Math.sin(a);
        s += '<path d="M' + x1.toFixed(2) + " " + y1.toFixed(2) + "L" + x2.toFixed(2) + " " + y2.toFixed(2) + '" opacity="' + [0.35, 0.42, 0.5, 0.6, 0.72, 0.85, 1, 0.3][i] + '"/>';
      }
      return S(s, 2.2);
    })()
  };
  var B = { "github": "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12", "gitlab": "m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z", "bitbucket": "M.778 1.213a.768.768 0 00-.768.892l3.263 19.81c.084.5.515.868 1.022.873H19.95a.772.772 0 00.77-.646l3.27-20.03a.768.768 0 00-.768-.891zM14.52 15.53H9.522L8.17 8.466h7.561z", "claude": "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z", "openAI": "M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z" };
  var GL = '<linearGradient id="fc-gl" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#FCA326"/><stop offset=".5" stop-color="#FC6D26"/><stop offset="1" stop-color="#E24329"/></linearGradient>';
  var BB = '<linearGradient id="fc-bb" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2684FF"/><stop offset="1" stop-color="#0052CC"/></linearGradient>';
  var MK = {
    github: '<svg viewBox="0 0 24 24"><path fill="var(--t1)" d="' + B.github + '"/></svg>',
    gitlab: '<svg viewBox="0 0 24 24"><defs>' + GL + '</defs><path fill="url(#fc-gl)" d="' + B.gitlab + '"/></svg>',
    bitbucket: '<svg viewBox="0 0 24 24"><defs>' + BB + '</defs><path fill="url(#fc-bb)" d="' + B.bitbucket + '"/></svg>',
    claude: '<svg viewBox="0 0 24 24"><path fill="#D97757" d="' + B.claude + '"/></svg>',
    codex: '<svg viewBox="0 0 24 24"><path fill="var(--t1)" d="' + B.openAI + '"/></svg>'
  };
  var PROVIDER = { github: "GitHub", gitlab: "GitLab", bitbucket: "Bitbucket" };

  // Preview avatars (PreviewAvatarLoader): FNV-1a of the seed, a 5 x 5 mirrored pattern on a pale ground.
  function hsb(h, s, v) {
    var hh = h * 6, c = v * s, x = c * (1 - Math.abs((hh % 2) - 1)), m = v - c, i = Math.floor(hh) % 6;
    var rgb = [[c, x, 0], [x, c, 0], [0, c, x], [0, x, c], [x, 0, c], [c, 0, x]][i];
    return "rgb(" + rgb.map(function (n) { return Math.round((n + m) * 255); }).join(",") + ")";
  }
  function avatar(seed) {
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
    return '<svg viewBox="0 0 120 120"><rect width="120" height="120" fill="' + hsb(hue, 0.18, 0.96) + '"/><g fill="' + hsb(hue, 0.55, 0.72) + '" shape-rendering="crispEdges">' + cells + "</g></svg>";
  }

  var ic = function (name, cls) { return '<span class="fc-ic' + (cls ? " " + cls : "") + '">' + I[name] + "</span>"; };
  var mk = function (name) { return '<span class="fc-mk">' + MK[name] + "</span>"; };
  var esc = function (s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); };
  var $ = function (root, sel) { return root.querySelector(sel); };
  var show = function (el) { if (!el) return el; void el.offsetWidth; el.classList.add("on"); return el; };

  /* ---------- Runner: live (kit ctx), seek (debug) or still (reduced motion) ---------- */
  function runner(ctx, canvas, mode) {
    var vt = 0;
    var frozen = function () { return new Promise(function () {}); };
    var fakeCursor = null;
    var cur = function () {
      if (!mode) return ctx.cursor;
      if (!fakeCursor) fakeCursor = new MC.Cursor(canvas, { stopped: false, wait: function () { return Promise.resolve(); } });
      return fakeCursor;
    };
    var A = {
      live: !mode,
      isStill: !!(mode && mode.still),
      wait: function (ms) {
        if (!mode) return ctx.wait(ms);
        vt += ms;
        if (mode.at != null && vt >= mode.at) return frozen();
        return Promise.resolve();
      },
      /** Reduced motion freezes here: the scene's most telling complete frame. */
      still: function () { return mode && mode.still ? frozen() : Promise.resolve(); },
      move: function (target, o) {
        o = o || {};
        if (!mode) return ctx.cursor.moveTo(target, o);
        if (mode.still) return Promise.resolve();
        var c = cur(), p = c.point(target);
        c.x = p.x; c.y = p.y; c.place(); c.show();
        return A.wait(o.ms || 650);
      },
      hide: function () { if (!mode || !mode.still) cur().hide(); },
      press: function (el, o) {
        o = o || {};
        return A.move(o.at ? { el: el, x: o.at[0], y: o.at[1] } : el, o).then(function () {
          el.classList.add("hov");
          return A.wait(o.dwell || 220);
        }).then(function () {
          if (!mode) return ctx.cursor.click({ el: el, hold: 150 });
          return A.wait(150);
        }).then(function () { el.classList.remove("hov"); });
      },
      type: function (el, text) {
        if (!mode) return ctx.type(el, text);
        el.textContent = text;
        return A.wait(text.length * 72);
      }
    };
    return A;
  }

  /* ---------- Stage setup: fit the 600 pt canvas into the column ---------- */
  function mount(stage) {
    stage.innerHTML = "";
    var canvas = MC.h('<div class="fc-canvas"><div class="fc-scene"></div></div>');
    stage.appendChild(canvas);
    var fit = function () {
      var w = stage.clientWidth || 600;
      var s = Math.min(1, w / 600);
      canvas.style.transform = s < 1 ? "scale(" + s + ")" : "";
      canvas.style.left = Math.max(0, (w - 600 * s) / 2) + "px";
      canvas.style.position = "absolute";
      stage.style.height = 600 * s + "px";
    };
    fit();
    if (window.ResizeObserver) new ResizeObserver(fit).observe(stage);
    else addEventListener("resize", fit);
    return canvas;
  }

  /** Scrolls a list's inner track so `el` sits near the top of the viewport (clamped to the end). */
  function scrollList(view, track, el, pad) {
    var max = Math.max(0, track.scrollHeight - view.clientHeight);
    var y = el ? Math.min(max, Math.max(0, el.offsetTop - (pad || 0))) : max;
    track.style.transform = "translateY(" + -y + "px)";
  }

  function codeCard(file, line, lines) {
    return '<div class="fc-code"><div class="fc-codeh">' + ic("doc") + '<span class="fc-ell">' + esc(file) + '</span><span class="ln">Line ' + line + "</span></div>" +
      '<div class="fc-lines">' + lines.map(function (l) {
        var cls = l[1] === "+" ? " add" : l[1] === "-" ? " del" : "";
        return '<div class="fc-l' + cls + (l[0] === line ? " hl" : "") + '"><span class="n">' + l[0] + '</span><span class="m">' + (l[1] === "-" ? "\u2212" : l[1] === "+" ? "+" : " ") +
          '</span><span class="c">' + esc(l[2]) + "</span></div>";
      }).join("") + "</div></div>";
  }

  /* =====================================================================================================
     8. Review with AI: findings as draft inline comments (D101)
     ===================================================================================================== */
  var SEV = {
    blocking: ["crit", "bangOctagon", "Blocking"],
    question: ["prog", "qbubble", "Question"],
    suggestion: ["attn", "bulb", "Suggestion"],
    nit: ["", "docSearch", "Nit"]
  };
  var REVIEWS = [
    { provider: "github", repo: "harborline/checkout-api", num: "#1290", short: "harborline/checkout-api#1290", age: "18m", title: "Apply gift cards at checkout",
      author: "Tomás", add: 86, del: 12, files: 3, agent: "claude", agentName: "Claude Code", mcp: true,
      steps: ["Reading the diff: 3 files", "Following FindGiftCard to its callers", "Checking each finding against the diff"],
      summary: "Clean change. One crash on expired cards; the rest is naming.",
      findings: [
        { sev: "blocking", file: "internal/giftcard/apply.go", line: 58, act: "keep",
          code: [[56, " ", "card, _ := store.FindGiftCard(ctx, code)"], [57, "+", "// take what's left on the card"], [58, "+", "total = total.Sub(card.Balance)"]],
          body: "FindGiftCard returns nil for an expired code, so line 58 panics on the first expired card. Return ErrGiftCardExpired before reading card.Balance." },
        { sev: "nit", file: "internal/giftcard/apply.go", line: 61, act: "discard",
          code: [[60, " ", "// never more than the order total"], [61, "+", "amt := min(total, card.Balance)"]],
          body: "`amt` could be `appliedMinor` to match the rest of the file." }
      ] },
    { provider: "gitlab", repo: "harborline/ledger", num: "!231", short: "harborline/ledger!231", age: "42m", title: "List payouts with their batches",
      author: "Priya", add: 64, del: 9, files: 2, agent: "codex", agentName: "Codex CLI", mcp: true,
      steps: ["Reading the diff: 2 files", "Counting queries in list_payouts", "Checking each finding against the diff"],
      summary: "Works, but the list makes one query per payout.",
      findings: [
        { sev: "blocking", file: "ledger/api/payouts.py", line: 34, act: "edit", addText: " Happy to pair on it.",
          code: [[33, " ", "for payout in page:"], [34, "+", "    payout.batch = Batch.get(id=payout.batch_id)"]],
          body: "One query per payout: a 500-row page makes 501 queries. Load the batches once with Batch.where(id__in=ids) and map them." },
        { sev: "suggestion", file: "ledger/api/payouts.py", line: 41, act: "keep",
          code: [[40, " ", "return (Payout.where(account=account)"], [41, "+", "        .order_by(\"created_at\"))"]],
          body: "Order by created_at, id. Two payouts in the same second can swap places between pages." }
      ] },
    { provider: "bitbucket", repo: "harborline/receipts", num: "#61", short: "harborline/receipts#61", age: "1h", title: "Download receipts as PDF",
      author: "Devon", add: 41, del: 3, files: 2, agent: "claude", agentName: "Claude Code", mcp: true,
      steps: ["Reading the diff: 2 files", "Tracing req.query.name to the file system", "Checking each finding against the diff"],
      summary: "One security problem: the file name comes from the URL.",
      findings: [
        { sev: "blocking", file: "src/routes/receipts.ts", line: 27, act: "keep",
          code: [[26, " ", "const name = req.query.name as string;"], [27, "+", "res.sendFile(path.join(RECEIPTS_DIR, name));"]],
          body: "name comes straight from the query string, so ?name=../../.env sends any file on the server. Look the receipt up by id and build the path yourself." },
        { sev: "question", file: "src/routes/receipts.ts", line: 24, act: "keep",
          code: [[24, "+", "router.get(\"/receipts/download\", requireLogin, async (req, res) => {"]],
          body: "Can a support agent download any customer's receipt, or only their own? requireLogin doesn't check the owner." }
      ] },
    { provider: "github", repo: "harborline/web-dashboard", num: "#944", short: "harborline/web-dashboard#944", age: "2h", title: "Live payout status",
      author: "Mei", add: 58, del: 14, files: 3, agent: "codex", agentName: "Codex CLI", mcp: false,
      summary: "The socket leaks on every render.",
      findings: [
        { sev: "blocking", file: "src/payouts/usePayoutStatus.ts", line: 22, act: "keep",
          code: [[21, " ", "export function usePayoutStatus(id: string) {"], [22, "+", "  const ws = new WebSocket(`${WS_URL}/payouts/${id}`);"]],
          body: "The WebSocket opens on every render and never closes: 40 renders, 40 sockets. Open it in useEffect and close it in the cleanup." },
        { sev: "nit", file: "src/payouts/PayoutStatus.tsx", line: 9, act: "discard",
          code: [[9, "+", "const COLORS = { paid: \"green\", failed: \"red\" };"]],
          body: "Use the status tokens from theme.ts instead of color names." }
      ] }
  ];

  function findingCard(f, agentName) {
    var s = SEV[f.sev];
    return MC.h('<div class="fc-find fc-in">' +
      '<div class="fc-row"><span class="fc-cb on">' + ic("check") + '</span><span class="fc-chip ' + s[0] + '">' + ic(s[1]) + s[2] + "</span>" +
      '<span class="loc fc-ell fc-grow">' + esc(f.file + ":" + f.line) + '</span><span class="fc-chip st">' + ic("pencil") + "Draft</span></div>" +
      codeCard(f.file.split("/").pop(), f.line, f.code) +
      '<p class="body">' + esc(f.body) + "</p>" +
      '<p class="note">Written by the agent. Shown as text: links and formatting aren\'t followed.</p>' +
      '<div class="acts"><span class="fc-btn post">Post\u2026</span><span class="fc-btn edit">Edit</span><span class="fc-btn disc">Discard</span></div>' +
      "</div>");
  }

  var headline = function (drafts, posted) {
    if (drafts === 0) return posted === 0 ? "No draft comments left" : posted + " comment" + (posted === 1 ? "" : "s") + " posted";
    return drafts + " draft comment" + (drafts === 1 ? "" : "s") + (posted > 0 ? ", " + posted + " posted" : "");
  };

  async function sceneReview(A, c, root) {
    root.innerHTML = "";
    var pr = MC.h('<div class="fc-card fc-pr fc-in">' +
      '<div class="fc-row ref">' + mk(c.provider) + "<b>" + c.repo + "</b><span>" + c.num + '</span><span class="fc-t3">\u00b7 ' + c.age + "</span></div>" +
      '<h4 class="fc-ell" style="max-width:360px">' + esc(c.title) + "</h4>" +
      '<div class="fc-row meta"><span class="fc-chip prog">' + ic("eye") + "Review requested</span><span>by " + c.author + '</span><span><span class="add">+' + c.add +
      '</span> <span class="del">\u2212' + c.del + "</span> \u00b7 " + c.files + " files</span></div>" +
      '<div class="fc-big sm"><span class="lbl">' + ic("sparkle") + 'Review with AI</span><span class="split">' + ic("chevD") + "</span></div>" +
      '<div class="focus">' + ic("sparkle") + "Full review" + ic("chevD") + "</div></div>");
    root.appendChild(pr);
    show(pr);
    await A.wait(900);
    var big = $(pr, ".fc-big");
    await A.press(big, { at: [0.42, 0.5] });
    big.classList.add("gone");
    show($(pr, ".focus"));

    // The handoff, compressed to one strip: over MCP the agent claims the review task; when MCP isn't set up, the
    // card's banner says so, the full prompt goes over and the owner pastes the findings.
    var strip = MC.h('<div class="fc-card fc-strip fc-in">' + mk(c.agent) +
      '<div class="fc-grow"><div class="what"></div><div class="sub fc-ell"></div></div></div>');
    var say = function (what, sub) { $(strip, ".what").textContent = what; $(strip, ".sub").textContent = sub; };
    var short = c.agent === "codex" ? "Codex" : "Claude Code"; // the card says Codex, the working state Codex CLI
    var go = MC.h('<span class="fc-btn">' + mk(c.agent).replace("fc-mk", "fc-ic") + "Open in " + short + ic("arrowR") + "</span>");
    var setUp = MC.h('<span class="fc-btn">Set Up\u2026</span>');
    if (c.mcp) say("Open in your coding agent", "Findings come back as draft comments.");
    else say("MCP isn't set up for " + short + ".", "With it, the agent reports back here on its own.");
    strip.appendChild(c.mcp ? go : setUp);
    strip.style.paddingLeft = "16px";
    root.appendChild(strip);
    await A.wait(250);
    show(strip);
    await A.wait(1500);
    if (!c.mcp) {
      await A.wait(700);
      say("Open in your coding agent", "The full prompt works too. You paste the findings back.");
      setUp.replaceWith(go);
    }
    await A.wait(500);
    await A.press(go);
    var list, track, findings = [];
    var view = MC.h('<div class="fc-list"><div class="fc-listin"></div></div>');
    if (c.mcp) {
      strip.style.paddingLeft = "9px";
      strip.innerHTML = '<span class="fc-agentring">' + ic("sparkle") + '</span><div class="fc-grow"><div class="what">' + c.agentName +
        ' is working</div><div class="sub fc-ell">Claimed just now over MCP</div></div><span class="fc-chip prog">' + ic("sparkle") + "Review</span>";
      var sub = $(strip, ".sub");
      await A.wait(1100);
      for (var i = 0; i < c.steps.length; i++) {
        sub.textContent = c.steps[i];
        await A.wait(1300);
      }
      $(strip, ".fc-agentring").classList.add("done");
      $(strip, ".fc-agentring").innerHTML = ic("check");
      $(strip, ".what").textContent = c.findings.length + " findings, every line checked against the diff";
      sub.textContent = "Sent with submit_review_findings. Nothing was posted.";
      var chip = $(strip, ".fc-chip");
      chip.className = "fc-chip ok";
      chip.innerHTML = ic("check") + "Ready";
    } else {
      // Without MCP: the agent prints a findings block at the end of its answer; the owner pastes it.
      strip.innerHTML = mk(c.agent) + '<div class="fc-grow"><div class="what">' + c.agentName + ' is reviewing in Terminal</div><div class="sub fc-ell">Without MCP, it prints its findings at the end of its answer.</div></div>' +
        '<span class="fc-btn pri paste">Paste Findings\u2026</span>';
      await A.wait(2200);
      await A.press($(strip, ".paste"));
      var sheet = MC.h('<div class="fc-card fc-appr fc-in" style="top:112px"><h5>Paste the agent\'s findings</h5>' +
        '<p class="tgt">MergeCue reads the findings block at the end, checks every file and line against the pull request\'s diff, and adds them as draft comments. Nothing is posted.</p>' +
        '<pre class="ans"> </pre><div class="btns"><span class="fc-btn clip">Paste from Clipboard</span><span class="fc-btn dim">Cancel</span><span class="fc-btn pri dim add">Add Findings</span></div></div>');
      var dim0 = MC.h('<div class="fc-dim"></div>');
      root.appendChild(dim0);
      root.appendChild(sheet);
      show(dim0);
      show(sheet);
      await A.wait(1300);
      await A.press($(sheet, ".clip"));
      $(sheet, ".ans").textContent = "Two problems, one blocking.\n\n```json\n{\"findings\": [\n  {\"file\": \"src/payouts/usePayoutStatus.ts\", \"line\": 22,\n   \"severity\": \"blocking\", \"body\": \"The WebSocket opens on...\"},\n  {\"file\": \"src/payouts/PayoutStatus.tsx\", \"line\": 9,\n   \"severity\": \"nit\", \"body\": \"Use the status tokens...\"}\n]}\n```";
      $(sheet, ".add").classList.remove("dim");
      await A.wait(2200);
      await A.press($(sheet, ".add"));
      sheet.classList.add("fc-gone");
      dim0.classList.remove("on");
      strip.innerHTML = '<span class="fc-agentring done">' + ic("check") + '</span><div class="fc-grow"><div class="what">2 findings pasted from ' + c.agentName +
        '\'s answer</div><div class="sub fc-ell">Every file and line checked against the diff. Nothing was posted.</div></div><span class="fc-chip ok">' + ic("check") + "Ready</span>";
      strip.style.paddingLeft = "9px";
      await A.wait(300);
      sheet.remove();
      dim0.remove();
    }

    // Findings panel: headline, the agent's summary, one card per finding, Post Selected.
    root.appendChild(view);
    track = $(view, ".fc-listin");
    var head = MC.h('<div><div class="fc-sechead">' + ic("sparkle") + '<span class="hl">' + headline(c.findings.length, 0) + "</span></div><p>" + esc(c.summary) + "</p></div>");
    track.appendChild(head);
    head.classList.add("fc-in");
    show(head);
    for (var k = 0; k < c.findings.length; k++) {
      var card = findingCard(c.findings[k], c.agentName);
      track.appendChild(card);
      findings.push(card);
      await A.wait(260);
      show(card);
    }
    var foot = MC.h('<div class="fc-foot fc-in"><span class="fc-btn pri postsel">Post ' + c.findings.length + ' Selected</span><span class="fc-btn">Mark Done</span><span class="fc-btn">Run Again</span></div>');
    track.appendChild(foot);
    show(foot);
    await A.wait(2600);

    var drafts = c.findings.length;
    var hl = $(head, ".hl");
    for (var j = 0; j < c.findings.length; j++) {
      var f = c.findings[j], el = findings[j];
      scrollList(view, track, el, 6);
      await A.wait(j === 0 ? 400 : 1000);
      if (f.act === "discard") {
        await A.wait(1200);
        await A.press($(el, ".disc"));
        el.classList.add("discarded");
        $(el, ".fc-cb").remove();
        var st = $(el, ".st");
        st.innerHTML = ic("trash") + "Discarded";
        $(el, ".acts").innerHTML = '<span class="fc-btn">Restore</span>';
        drafts--;
        hl.textContent = headline(drafts, 0);
        await A.wait(1200);
      } else if (f.act === "edit") {
        await A.wait(1600);
        await A.press($(el, ".edit"));
        var body = $(el, ".body");
        var editor = MC.h('<div class="editor"><span>' + esc(f.body) + '</span><span class="add"></span></div>');
        body.replaceWith(editor);
        $(el, ".acts").innerHTML = '<span class="fc-btn pri save">Save</span><span class="fc-btn">Cancel</span>';
        await A.wait(500);
        await A.type($(editor, ".add"), f.addText);
        await A.wait(500);
        await A.press($(el, ".save"));
        var nb = MC.h('<p class="body"></p>');
        nb.textContent = f.body + f.addText;
        editor.replaceWith(nb);
        $(el, ".note").textContent = "Edited by you. The agent's text is kept in the history.";
        $(el, ".acts").innerHTML = '<span class="fc-btn post">Post\u2026</span><span class="fc-btn">Edit</span><span class="fc-btn">Discard</span>';
        await A.wait(1300);
      } else {
        await A.wait(1700);
      }
    }
    var postsel = $(foot, ".postsel");
    postsel.textContent = drafts <= 1 ? "Post Selected" : "Post " + drafts + " Selected";
    scrollList(view, track, A.isStill ? head : null, 0);
    await A.wait(900);
    await A.still();
    await A.press(postsel);

    // The review gate: the exact text to approve, then each draft is posted on its line.
    var kept = c.findings.filter(function (f) { return f.act !== "discard"; });
    var bodyText = kept.length === 1 ? kept[0].body + (kept[0].addText || "") :
      kept.map(function (f) { return f.file + ":" + f.line + " (" + SEV[f.sev][2].toLowerCase() + ")\n" + f.body + (f.addText || ""); }).join("\n\n");
    var appr = MC.h('<div class="fc-card fc-appr fc-in"><h5>' + (kept.length === 1 ? "Post comment on " : "Post " + kept.length + " comments on ") + c.short + "</h5>" +
      '<p class="tgt">' + (kept.length === 1 ? esc(kept[0].file + ":" + kept[0].line) + " on " + c.short : kept.length + " lines on " + c.short) + "</p>" +
      '<p class="by">Produced by ' + c.agentName + "</p><pre>" + esc(bodyText) + '</pre><p class="fp">Fingerprint 7c1e94b2d0a3\u2026</p>' +
      '<div class="btns"><span class="fc-btn">Decline</span><span class="fc-btn">Cancel</span><span class="fc-btn pri ok">' + (kept.length === 1 ? "Post Comment" : "Post " + kept.length + " Comments") + '</span></div></div>');
    var dim = MC.h('<div class="fc-dim"></div>');
    root.appendChild(dim);
    root.appendChild(appr);
    show(dim);
    show(appr);
    await A.wait(2800);
    await A.press($(appr, ".ok"));
    appr.classList.add("fc-gone");
    dim.classList.remove("on");
    for (var p = 0; p < c.findings.length; p++) {
      if (c.findings[p].act === "discard") continue;
      var card2 = findings[p];
      var cb = $(card2, ".fc-cb");
      if (cb) cb.remove();
      var st2 = $(card2, ".st");
      st2.className = "fc-chip ok st";
      st2.innerHTML = ic("check") + "Posted";
      $(card2, ".acts").innerHTML = '<span class="fc-btn">View on ' + PROVIDER[c.provider] + ic("open") + "</span>";
      await A.wait(350);
    }
    appr.remove();
    dim.remove();
    hl.textContent = headline(0, kept.length);
    foot.innerHTML = '<span class="fc-btn">Mark Done</span><span class="fc-t2" style="font-size:12px">Posted on ' + PROVIDER[c.provider] + ", on the lines the agent pointed at.</span>";
    scrollList(view, track, head, 0);
    await A.wait(3200);
    A.hide();
    await A.wait(500);
  }

  /* =====================================================================================================
     9. Fix all feedback: choose from the list, one task, one reply sheet (D99, D128)
     ===================================================================================================== */
  var FIXALL = [
    { provider: "github", repo: "harborline/web-dashboard", num: "#912", short: "harborline/web-dashboard#912", title: "Paginate and export payouts",
      meta: "Opened 7 h ago \u00b7 by sofiamarques \u00b7 2 commits", agentName: "Claude Code", task: "mc_7f3k2p",
      check: { name: "ci / e2e (chromium)", what: "1 of 42 tests failed", tests: "27 passed" },
      status: ["Investigating: 3 review threads and the failing CSV e2e test", "Editing: page size cap, debounced search, CSV amounts", "Testing: npm run test:payouts"],
      threads: [
        { who: "Mei", loc: "payouts.ts:23", q: "A crafted URL can ask for pageSize=50000. Cap it on the server too.", out: "addressed",
          reply: "Clamped `pageSize` to 200 on the server and in the hook, so a crafted URL can't pull 50k rows anymore." },
        { who: "Aaron", loc: "PayoutsTable.tsx:91", q: "Search fires a request on every keystroke. Debounce it?", out: "addressed",
          reply: "Search now goes through the shared `useDebouncedValue` hook at 300 ms: one request per pause, not per keystroke." },
        { who: "Mei", loc: "exportCsv.ts:18", q: "amount / 100 gives 2450.1 in the CSV. Finance needs two decimals.", out: "addressed",
          reply: "Amounts are now exported as fixed two-decimal strings built from the minor units (2450.10). That also fixes the e2e export test." },
        { who: "Tomás", loc: "PayoutsTable.tsx:84", q: "Keep page and search in the URL so a refresh doesn't lose them.", skip: true }
      ] },
    { provider: "gitlab", repo: "harborline/ledger", num: "!231", short: "harborline/ledger!231", title: "Settle payouts in batches",
      meta: "Opened yesterday \u00b7 by sofiamarques \u00b7 4 commits", agentName: "Codex CLI", task: "mc_q8n4tz",
      status: ["Investigating: 3 review threads", "Editing: one transaction per batch, rename max_batch", "Testing: pytest tests/settlement -q"],
      threads: [
        { who: "Devon", loc: "settlement.py:77", q: "This opens a transaction per payout. One per batch?", out: "addressed",
          reply: "One transaction per batch now. Settling 500 payouts in the test went from 9.2 s to 0.4 s." },
        { who: "Priya", loc: "batch.py:19", q: "`max_batch` reads like an amount of money. `max_batch_size`?", out: "addressed",
          reply: "Renamed to `max_batch_size`, including the setting. The old key still loads with a deprecation warning." },
        { who: "Priya", loc: "settlement.py:52", q: "What happens to the batch if the bank rejects one payout?", out: "needs",
          reply: "The rejected payout is marked failed and the rest of the batch settles. Retrying it automatically is your call.",
          reason: "Needs a product decision" }
      ] },
    { provider: "bitbucket", repo: "harborline/receipts", num: "#64", short: "harborline/receipts#64", title: "Upload receipts in the background",
      meta: "Opened 3 h ago \u00b7 by sofiamarques \u00b7 3 commits", agentName: "Claude Code", task: "mc_b2h9wd",
      check: { name: "Pipeline: lint", what: "1 problem (1 error)", tests: "9 passed" },
      status: ["Investigating: 3 review threads and the lint error", "Editing: await the upload, offline state, error banner", "Testing: npm run lint && npm test -- sync"],
      threads: [
        { who: "Aaron", loc: "sync.ts:42", q: "If the upload fails, does the user ever find out?", out: "addressed",
          reply: "The upload is awaited now, and a failure shows a banner with Retry. That was also the lint error." },
        { who: "Mei", loc: "sync.ts:12", q: "Could we reuse RetryQueue from payments-core here?", out: "declined",
          reply: "Kept the local queue: `RetryQueue` needs the payments-core database, which receipts can't reach. Glad to revisit if we share it.",
          reason: "Would add a dependency on payments-core" },
        { who: "Aaron", loc: "ReceiptList.tsx:30", q: "The spinner never stops when you're offline.", out: "addressed",
          reply: "Offline now shows \"Waiting for a connection\" instead of the spinner, and uploads resume when you're back." }
      ] }
  ];
  var OUT = {
    addressed: ['fc-chip ok', "check", "Addressed"],
    needs: ['fc-chip attn', "personQ", "Needs you"],
    declined: ['fc-chip', "xOctagon", "Declined"]
  };

  async function sceneFixAll(A, c, root) {
    root.innerHTML = "";
    var total = c.threads.length + (c.check ? 1 : 0);
    // What stays checked in the list; `skip` marks the comment Sofia unchecks and keeps for herself.
    var covered = c.threads.filter(function (t) { return !t.skip; });
    var plural = function (n, what) { return n + " " + what + (n === 1 ? "" : "s"); };
    var reviewers = c.threads.map(function (t) { return t.who; }).filter(function (v, i, a) { return a.indexOf(v) === i; });
    var pr = MC.h('<div class="fc-card fc-prd fc-in">' +
      '<div class="fc-row top">' + mk(c.provider) + '<span class="ref">' + c.repo + ' <span class="num">' + c.num + "</span></span>" +
      '<span class="fc-grow"></span><span class="fc-btn fixall">' + ic("wand") + '<span class="lbl">Fix all (' + total + ")</span></span></div>" +
      '<div class="fc-row" style="margin-top:10px">' + (c.check ? '<span class="fc-chip stroke crit"><span class="dot"></span>CI failed</span>' : "") +
      '<span class="fc-chip attn">' + ic("bubble") + c.threads.length + " open threads from " + reviewers.length + " reviewers</span></div>" +
      "<h4>" + esc(c.title) + '</h4><p class="meta">' + c.meta + "</p></div>");
    root.appendChild(pr);
    show(pr);
    var fb = MC.h('<div class="fc-fb"></div>');
    root.appendChild(fb);
    var rows = c.threads.map(function (t, i) {
      var r = MC.h('<div class="fc-fbr fc-in"><span class="av">' + avatar(t.who.toLowerCase()) + '</span><div class="fc-grow"><div class="who fc-ell">' + t.who +
        ' <span class="mono">' + esc(t.loc) + '</span></div><div class="q fc-ell">' + esc(t.q) + '</div></div><span class="st fc-t3" style="font-size:12px">' + (12 + i * 9) + "m</span></div>");
      fb.appendChild(r);
      return r;
    });
    if (c.check) {
      var cr = MC.h('<div class="fc-fbr fc-in"><span class="xi">' + ic("xmarkCircleFill") + '</span><div class="fc-grow"><div class="who fc-ell">' + esc(c.check.name) +
        '</div><div class="q fc-ell">' + esc(c.check.what) + '</div></div><span class="st"><span class="fc-chip stroke crit">Failed</span></span></div>');
      fb.appendChild(cr);
      rows.push(cr);
    }
    for (var i = 0; i < rows.length; i++) { await A.wait(140); show(rows[i]); }
    await A.wait(2400);

    var btn = $(pr, ".fixall");
    await A.press(btn);
    // FeedbackSelectionSheet: every open comment and failing check, all checked; uncheck what stays out.
    var fixTitle = function (n) { return "Fix " + plural(n, "Comment") + (c.check ? " and 1 Check" : ""); };
    var pick = MC.h('<div class="fc-card fc-sheet fc-pick fc-in"><div class="hd"><span class="hdi">' + ic("wand") + "</span><div><h5>Fix feedback on " + c.short + "</h5>" +
      "<p>Everything you check goes to your agent as one task. You approve each reply before it is posted.</p></div></div>" +
      '<div class="scin">' + c.threads.map(function (t) {
        return '<div class="fc-rb"><div class="fc-row"><span class="fc-cb on">' + ic("check") + "</span>" + ic("bubble") + '<span class="loc fc-grow fc-ell">' + esc(t.loc) +
          ' <span class="fc-t2">\u00b7 ' + t.who + '</span></span></div><p class="quote">' + esc(t.q) + "</p></div>";
      }).join("") + (c.check ? '<div class="fc-rb"><div class="fc-row"><span class="fc-cb on">' + ic("check") + '</span><span class="xo">' + ic("xOctagon") + '</span><span class="loc fc-grow fc-ell">' +
        esc(c.check.name) + '</span></div><p class="quote">' + esc(c.check.what) + "</p></div>" : "") + "</div>" +
      '<div class="ft"><span class="fc-btn lg all">Uncheck All</span><span class="fc-grow"></span><span class="fc-btn lg">Cancel</span><span class="fc-btn lg pri go">' + fixTitle(c.threads.length) + "</span></div></div>");
    root.appendChild(pick);
    show(pick);
    await A.wait(1700);
    for (var u = 0; u < c.threads.length; u++) {
      if (!c.threads[u].skip) continue;
      var box = pick.querySelectorAll(".fc-cb")[u];
      await A.press(box);
      box.classList.remove("on");
      $(pick, ".all").textContent = "Check All";
      $(pick, ".go").textContent = fixTitle(covered.length);
      await A.wait(900);
    }
    await A.press($(pick, ".go"));
    pick.classList.add("fc-gone");
    await A.wait(350);
    pick.remove();
    $(btn, ".lbl").textContent = "View Fix all task";
    for (var j = 0; j < rows.length; j++) {
      if (c.threads[j] && c.threads[j].skip) continue;
      rows[j].classList.add("intask");
      $(rows[j], ".st").innerHTML = '<span class="fc-chip prog">' + ic("sparkle") + "In task</span>";
      await A.wait(110);
    }
    var task = MC.h('<div class="fc-card fc-task fc-in"><div class="fc-row"><span class="fc-agentring done" style="color:var(--vio)">' + ic("wand") + '</span><div class="fc-grow">' +
      '<div class="ttl">Fix all feedback</div><div class="sub">Task ' + c.task + " covers " + covered.length + " review threads" + (c.check ? " and 1 failing check" : "") +
      '. Ready to start, awaiting an agent.</div></div><span class="fc-btn go">' + ic("sparkle") + "Open in " + c.agentName + "</span></div>" +
      '<div class="status fc-row"><span class="fc-chip prog ph">Waiting</span><span class="fc-ell txt fc-t2">One prompt, every thread, the diff and the CI log.</span></div>' +
      '<div class="fc-phases"><i></i><i></i><i></i><i></i><i></i></div></div>');
    root.appendChild(task);
    await A.wait(200);
    show(task);
    await A.wait(1500);
    await A.press($(task, ".go"));
    var ring = $(task, ".fc-agentring");
    ring.className = "fc-agentring";
    ring.removeAttribute("style");
    ring.innerHTML = ic("sparkle");
    $(task, ".ttl").textContent = c.agentName + " is working";
    $(task, ".sub").textContent = "Fix all feedback \u00b7 claimed just now \u00b7 last heartbeat just now";
    $(task, ".go").remove();
    var ph = $(task, ".ph"), txt = $(task, ".txt"), bars = task.querySelectorAll(".fc-phases i");
    var names = ["Investigating", "Editing", "Testing"], barAt = [1, 3, 4];
    for (var s = 0; s < c.status.length; s++) {
      ph.textContent = names[s];
      txt.textContent = c.status[s];
      txt.classList.remove("fc-t2");
      for (var b = 0; b < barAt[s]; b++) bars[b].classList.add("on");
      await A.wait(1900);
    }
    bars[4].classList.add("on");
    // Result: one reply per thread (submit_result.thread_replies), the check fixed by the same patch.
    ring.className = "fc-agentring done";
    ring.innerHTML = ic("check");
    $(task, ".ttl").textContent = "Ready for review";
    $(task, ".sub").textContent = "One patch for everything, and a reply for each thread. Nothing posted yet.";
    for (var r2 = 0; r2 < c.threads.length; r2++) {
      if (c.threads[r2].skip) continue;
      var o = OUT[c.threads[r2].out];
      rows[r2].classList.remove("intask");
      $(rows[r2], ".st").innerHTML = '<span class="' + o[0] + '">' + ic(o[1]) + o[2] + "</span>";
      await A.wait(160);
    }
    if (c.check) rows[rows.length - 1].classList.remove("intask");
    if (c.check) $(rows[rows.length - 1], ".st").innerHTML = '<span class="fc-chip ok">' + ic("flask") + c.check.tests + "</span>";
    var postable = covered.filter(function (t) { return t.reply; }).length;
    var status = $(task, ".status");
    status.innerHTML = '<span class="fc-btn rev">Review ' + postable + " replies\u2026</span>" +
      '<span class="fc-t2" style="font-size:12px">Every reply in one sheet. Each one is still previewed and approved.</span>';
    await A.wait(2200);
    await A.press($(status, ".rev"));

    // ReplyBatchSheet.
    var included = covered.map(function (t) { return t.out !== "needs"; });
    var count = function () { return included.filter(Boolean).length; };
    var needs = covered.filter(function (t) { return t.out === "needs"; }).length;
    var summary = function () { return count() + " of " + postable + " replies checked" + (needs ? " \u00b7 " + needs + " need" + (needs === 1 ? "s" : "") + " your answer" : ""); };
    var sheet = MC.h('<div class="fc-card fc-sheet fc-in"><div class="hd"><span class="hdi">' + ic("bubbles") + '</span><div><h5>Approve replies on ' + c.short + "</h5>" +
      "<p>Only checked replies are posted, one at a time. MergeCue re-reads each thread right before posting, skips one that changed, and stops if new commits were pushed.</p></div></div>" +
      '<div class="sc"><div class="scin"></div></div><div class="ft"><span class="sum">' + summary() + '</span><span class="fc-btn lg">Cancel</span><span class="fc-btn lg pri post">' + (count() === 1 ? "Post 1 Reply" : "Post " + count() + " Replies") + "</span></div></div>");
    var scin = $(sheet, ".scin"), sc = $(sheet, ".sc");
    var rbs = covered.map(function (t, i) {
      var o = OUT[t.out];
      var rb = MC.h('<div class="fc-rb"><div class="fc-row"><span class="fc-cb' + (included[i] ? " on" : "") + '">' + ic("check") + '</span><span class="loc fc-grow fc-ell">' + esc(t.loc) +
        ' <span class="fc-t2">\u00b7 ' + t.who + '</span></span><span class="' + o[0] + '">' + ic(o[1]) + o[2] + "</span></div>" +
        '<p class="quote">' + esc(t.q) + '</p><p class="reply">' + esc(t.reply) + '</p><p class="hint">' + ic("pencil") + "Click the text to edit it" + ic("copy") + "</p>" +
        (t.reason ? '<p class="reason">' + ic("bubble") + esc(t.reason) + "</p>" : "") +
        '<p class="posted">' + ic(included[i] ? "checkCircleFill" : "minusCircle") + (included[i] ? "Posted" : "Not posted (declined)") + "</p></div>");
      if (!included[i]) $(rb, ".posted").classList.add("decl");
      scin.appendChild(rb);
      return rb;
    });
    root.appendChild(sheet);
    show(sheet);
    await A.wait(2600);
    // Read down the sheet like a person: one reply at a time.
    for (var q = 1; q < rbs.length; q++) {
      scrollList(sc, scin, rbs[q], 10);
      await A.wait(q === rbs.length - 1 ? 2600 : 2000);
    }
    scrollList(sc, scin, rbs[0], 10);
    await A.wait(900);
    await A.still();
    var post = $(sheet, ".post");
    await A.press(post);
    var ft = $(sheet, ".ft");
    ft.innerHTML = '<span class="fc-ic spin" style="width:15px;height:15px;color:var(--t2)">' + I.spinner + '</span><span class="sum">Posting\u2026</span>';
    for (var z = 0; z < rbs.length; z++) {
      scrollList(sc, scin, rbs[z], 10);
      await A.wait(420);
      show($(rbs[z], ".posted"));
      await A.wait(380);
    }
    ft.innerHTML = '<span class="sum">' + count() + " replies posted" + (needs ? ", 1 left for you to answer" : "") + '</span><span class="fc-btn lg pri done">Done</span>';
    await A.wait(3000);
    A.hide();
    await A.wait(500);
  }

  /* =====================================================================================================
     10. Red CI, explained (LogLineClassifier, BoundedText.logExcerpt, Investigate with AI)
     ===================================================================================================== */
  // Log lines: [text, kind]. kind: "" plain, "f" failure (LogLineClassifier.isFailure), "z" context the excerpt
  // folds, "o" the "[N lines omitted]" marker BoundedText.logExcerpt writes in its place.
  var CI = [
    { provider: "gitlab", repo: "harborline/ledger", num: "!214", system: "GitLab CI", job: "test:integration", status: "Failed", what: "Job failed: exit code 1",
      finished: "3 min ago", sha: "3a7c9e1", dur: "7 min", size: "48 KB", agentName: "Codex CLI",
      log: [
        ["$ go test ./internal/ledger/... -run Integration -count=1", ""],
        ["=== RUN   TestBatchWriterIntegration", ""],
        ["--- PASS: TestBatchWriterIntegration/preserves_order (0.84s)", "z"],
        ["--- PASS: TestBatchWriterIntegration/retries_on_conflict (1.02s)", "z"],
        ["--- PASS: TestBatchWriterIntegration/skips_empty_batches (0.11s)", "z"],
        ["--- PASS: TestBatchWriterIntegration/closes_cleanly (0.40s)", "z"],
        ["\u2026 [184 lines omitted] \u2026", "o"],
        ["=== RUN   TestBatchWriterIntegration/flushes_on_interval", ""],
        ["    batch_writer_integration_test.go:88: expected 1 flush within 250ms, got 0", ""],
        ["--- FAIL: TestBatchWriterIntegration/flushes_on_interval (5.01s)", "f"],
        ["--- FAIL: TestBatchWriterIntegration (5.86s)", "f"],
        ["FAIL\tharborline/ledger/internal/ledger\t6.214s", "f"],
        ["ok  \tharborline/ledger/internal/fx\t0.912s", ""],
        ["Cleaning up project directory and file based variables", ""],
        ["ERROR: Job failed: exit code 1", "f"]
      ],
      steps: [["Investigating", "Reading the log excerpt and batch_writer_integration_test.go"], ["Planning", "The test sleeps 250 ms and races the flush ticker"], ["Editing", "Drive the writer with a fake clock"], ["Testing", "go test ./internal/ledger/... -count=20"]],
      why: "Flaky, not broken. The test slept 250 ms and raced the flush ticker on a busy runner. It now drives the writer with a fake clock, so it can't race.",
      file: "internal/ledger/batch_writer_integration_test.go", line: 86,
      diff: [[85, " ", "w := NewBatchWriter(sink, WithClock(clock))"], [86, "-", "time.Sleep(250 * time.Millisecond)"], [86, "+", "clock.Advance(flushInterval)"], [87, " ", "require.Equal(t, 1, sink.Flushes())"]],
      cmd: "go test ./internal/ledger/... -count=20", passed: "140 passed" },
    { provider: "github", repo: "harborline/web-dashboard", num: "#931", system: "GitHub Actions", job: "typecheck", status: "Failed", what: "1 error in src/payouts/exportCsv.ts",
      finished: "6 min ago", sha: "b81f0d2", dur: "1 min", size: "12 KB", agentName: "Claude Code",
      log: [
        ["Run npm ci", ""],
        ["added 1,284 packages, and audited 1,285 packages in 21s", "z"],
        ["found 0 vulnerabilities", "z"],
        ["\u2026 [38 lines omitted] \u2026", "o"],
        ["Run npm run typecheck", ""],
        ["> web-dashboard@2.14.0 typecheck", ""],
        ["> tsc --noEmit -p tsconfig.json", ""],
        ["src/payouts/exportCsv.ts(18,5): error TS2322: Type 'number | undefined'", "f"],
        ["  is not assignable to type 'number'.", ""],
        ["  Type 'undefined' is not assignable to type 'number'.", ""],
        ["18     row.amountMinor,", ""],
        ["       ~~~~~~~~~~~~~~~", ""],
        ["Found 1 error in src/payouts/exportCsv.ts:18", "f"],
        ["", ""],
        ["Error: Process completed with exit code 2.", "f"]
      ],
      steps: [["Investigating", "Reading the error and where amountMinor became optional"], ["Planning", "Drafts from the refunds change have no amount yet"], ["Editing", "Skip drafts in the export, keep the type strict"], ["Testing", "npm run typecheck && npm test -- exportCsv"]],
      why: "amountMinor became optional in the refunds change, because drafts have no amount yet. The export now skips drafts instead of writing NaN, and the type stays strict.",
      file: "src/payouts/exportCsv.ts", line: 16,
      diff: [[15, " ", "export function toCsv(rows: Payout[]): string {"], [16, "-", "  const lines = rows.map((row) => ["], [16, "+", "  const lines = rows.filter(isSettled).map((row) => ["]],
      cmd: "npm run typecheck && npm test -- exportCsv", passed: "12 passed" },
    { provider: "bitbucket", repo: "harborline/receipts", num: "#64", system: "Bitbucket Pipelines", job: "Pipeline: lint", status: "Failed", what: "1 problem (1 error, 0 warnings)",
      finished: "2 min ago", sha: "9e40c77", dur: "48 s", size: "6 KB", agentName: "Claude Code",
      log: [
        ["+ npx eslint . --max-warnings=0", ""],
        ["src/server: 0 errors", ""],
        ["src/shared: 0 errors", ""],
        ["/opt/atlassian/pipelines/agent/build/src/receipts/sync.ts", ""],
        ["  42:3  error  Promises must be awaited, end with a call to .catch,", "f"],
        ["        or be explicitly marked as ignored  @typescript-eslint/no-floating-promises", ""],
        ["", ""],
        ["\u2716 1 problem (1 error, 0 warnings)", "f"],
        ["", ""],
        ["Searching for test report files in directories named [test-results, ...]", "z"],
        ["Finished scanning for test reports. Found 0 test report files.", "z"],
        ["Merged test suites, total number tests is 0, with 0 failures and 0 errors.", ""],
        ["\u2026 [3 lines omitted] \u2026", "o"]
      ],
      steps: [["Investigating", "Reading sync.ts:42 and who calls syncReceipts"], ["Planning", "A failed upload is dropped without a trace"], ["Editing", "Await the upload, route errors to the retry queue"], ["Testing", "npm run lint && npm test -- sync"]],
      why: "Not just style: syncReceipts() ran without await, so a failed upload vanished silently. It's awaited now, and errors reach the retry queue.",
      file: "src/receipts/sync.ts", line: 42,
      diff: [[41, " ", "for (const receipt of pending) {"], [42, "-", "  syncReceipts(receipt);"], [42, "+", "  await syncReceipts(receipt).catch(queue.retryLater);"]],
      cmd: "npm run lint && npm test -- sync", passed: "9 passed" },
    { provider: "github", repo: "harborline/web-dashboard", num: "#940", system: "GitHub Actions", job: "test (jest)", status: "Failed", what: "1 snapshot failed from 1 test suite",
      finished: "9 min ago", sha: "40ac2e8", dur: "3 min", size: "31 KB", agentName: "Codex CLI",
      log: [
        ["PASS src/payouts/__tests__/exportCsv.test.ts", "z"],
        ["PASS src/payouts/__tests__/PayoutsTable.test.tsx", "z"],
        ["PASS src/receipts/__tests__/ReceiptList.test.tsx", "z"],
        ["\u2026 [96 lines omitted] \u2026", "o"],
        ["FAIL src/payouts/__tests__/PayoutRow.test.tsx", "f"],
        ["  \u25cf PayoutRow \u203a renders a pending payout", ""],
        ["    expect(received).toMatchSnapshot()", ""],
        ["    - Snapshot  - 1", ""],
        ["    + Received  + 1", ""],
        ["    -       Pending", ""],
        ["    +       Pending review", ""],
        [" \u203a 1 snapshot failed from 1 test suite.", "f"],
        ["Tests:       1 failed, 211 passed, 212 total", "f"]
      ],
      steps: [["Investigating", "Comparing the snapshot with this pull request's changes"], ["Planning", "\"Pending review\" is the new label from this PR"], ["Editing", "Update the one snapshot, nothing else"], ["Testing", "npx jest src/payouts"]],
      why: "The new text is intended: this pull request renames the status to \"Pending review\". Only the snapshot changed. No code was touched.",
      file: "src/payouts/__tests__/__snapshots__/PayoutRow.test.tsx.snap", line: 14,
      diff: [[13, " ", "<span className=\"status pending\">"], [14, "-", "  Pending"], [14, "+", "  Pending review"], [15, " ", "</span>"]],
      cmd: "npx jest src/payouts", passed: "212 passed" },
    { provider: "gitlab", repo: "harborline/ledger", num: "!219", system: "GitLab CI", job: "test:unit", status: "Timed out", what: "Job exceeded the 15 minute timeout",
      finished: "11 min ago", sha: "c5d1a90", dur: "15 min", size: "22 KB", agentName: "Claude Code",
      log: [
        ["$ pytest tests/settlement -q", ""],
        ["........................................ [ 97%]", ""],
        ["tests/settlement/test_fx.py::test_rates_refresh", ""],
        ["WARNING fx.client: rates request timed out, retrying (attempt 1)", "z"],
        ["WARNING fx.client: rates request timed out, retrying (attempt 2)", "z"],
        ["WARNING fx.client: rates request timed out, retrying (attempt 3)", "z"],
        ["WARNING fx.client: rates request timed out, retrying (attempt 4)", "z"],
        ["\u2026 [1,412 lines omitted] \u2026", "o"],
        ["WARNING fx.client: rates request timed out, retrying (attempt 1417)", ""],
        ["WARNING: step_script could not run to completion because the timeout was exceeded.", ""],
        ["ERROR: Job failed: execution took longer than 15m0s seconds", "f"]
      ],
      steps: [["Investigating", "Reading the retries in the log and fx/client.py"], ["Planning", "The test calls the real FX provider; the runner can't reach it"], ["Editing", "Recorded fixture in the test, 3 attempts at most in the client"], ["Testing", "pytest tests/settlement -q"]],
      why: "test_rates_refresh called the real FX provider, which the runner can't reach, and the client retried forever. The test uses the recorded fixture now, and the client gives up after 3 attempts.",
      file: "ledger/fx/client.py", line: 31,
      diff: [[30, " ", "@retry(wait=wait_exponential(max=30),"], [31, "-", "       stop=stop_never)"], [31, "+", "       stop=stop_after_attempt(3))"], [32, " ", "def fetch_rates(self) -> Rates:"]],
      cmd: "pytest tests/settlement -q", passed: "41 passed" }
  ];

  async function sceneCI(A, c, root) {
    root.innerHTML = "";
    var timed = c.status === "Timed out";
    var card = MC.h('<div class="fc-card fc-check fc-in">' +
      '<div class="fc-row src">' + mk(c.provider) + "<span><b>" + c.repo + "</b> " + c.num + " \u00b7 " + c.system + "</span></div>" +
      '<div class="fc-row"><span class="fc-ic xi">' + I[timed ? "clock" : "xmarkCircleFill"] + '</span><span class="nm">' + esc(c.job) + "</span>" +
      '<span class="fc-chip stroke crit">' + c.status + '</span><span class="fc-chip">Required</span><span class="fc-grow"></span><span class="fc-btn">Open log' + ic("open") + "</span></div>" +
      '<p class="summ">' + esc(c.what) + "</p>" +
      '<div class="fc-row mt"><span>' + ic("clock") + "Finished " + c.finished + '</span><span class="mono">' + ic("number") + c.sha + "</span><span>" + ic("timer") + c.dur + "</span></div>" +
      '<div class="fc-row lab">' + ic("shield") + 'CI output (untrusted)<span class="fc-chip" style="height:19px">' + ic("scissors") + 'Excerpt</span><span class="fc-grow"></span><span class="fc-t3" style="font-weight:400">' + c.size + " total</span></div>" +
      '<div class="fc-log"><div class="lin"></div><div class="scan"></div></div></div>');
    root.appendChild(card);
    show(card);
    var lin = $(card, ".lin"), log = $(card, ".fc-log"), scan = $(card, ".scan");
    var els = c.log.map(function (l) {
      var e = MC.h('<div class="ll"></div>');
      e.textContent = l[0] || " ";
      if (l[1] === "f") e.classList.add("fail");
      if (l[1] === "o") e.classList.add("omit", "fold");
      return e;
    });
    await A.wait(700);
    // Read the log: lines arrive, the excerpt follows the end.
    for (var i = 0; i < els.length; i++) {
      if (c.log[i][1] === "o") continue;
      lin.appendChild(els[i]);
      var over = lin.scrollHeight - (log.clientHeight - 4);
      lin.style.transform = over > 0 ? "translateY(" + -over + "px)" : "";
      await A.wait(70);
    }
    for (var o = 0; o < els.length; o++) if (c.log[o][1] === "o") lin.insertBefore(els[o], els[o + 1] && els[o + 1].parentNode ? els[o + 1] : null);
    await A.wait(500);
    lin.style.transition = "transform 0.5s cubic-bezier(0.2, 0.8, 0.2, 1)";
    lin.style.transform = "";
    await A.wait(500);
    // Classify: a scan line passes; failures turn red ("0 failures" stays plain), the rest folds away.
    scan.classList.add("on");
    var top = 14;
    for (var k = 0; k < els.length; k++) {
      var kind = c.log[k][1];
      scan.style.top = top + "px";
      if (kind === "f") els[k].classList.add("cls");
      if (kind === "z") els[k].classList.add("fold");
      if (kind === "o") els[k].classList.remove("fold");
      if (kind !== "z") top += 15;
      await A.wait(kind === "f" ? 260 : 110);
    }
    scan.classList.remove("on");
    await A.wait(2200);

    var go = MC.h('<div class="fc-big fc-ci-go fc-in"><span class="lbl">' + ic("sparkle") + 'Investigate with AI</span><span class="split">' + ic("chevD") + "</span></div>");
    root.appendChild(go);
    show(go);
    await A.wait(900);
    await A.press(go, { at: [0.45, 0.5] });
    var work = MC.h('<div class="fc-card fc-work fc-in"><div class="fc-row"><span class="fc-agentring">' + ic("sparkle") + '</span><div class="fc-grow"><div class="ttl">' + c.agentName +
      ' is working</div><div class="sub">Claimed just now \u00b7 last heartbeat just now \u00b7 with the log excerpt and the diff, in its own worktree</div></div></div>' +
      '<div class="stl"><span class="fc-chip prog ph"></span><span class="fc-ell txt"></span></div>' +
      '<div class="fc-phases"><i></i><i></i><i></i><i></i><i></i></div>' +
      '<div class="fc-phases" style="margin-top:0"><span>Investigating</span><span>Planning</span><span>Editing</span><span>Testing</span><span>Finalizing</span></div></div>');
    root.appendChild(work);
    show(work);
    go.classList.add("fc-gone");
    var ph = $(work, ".ph"), txt = $(work, ".txt"), bars = work.querySelectorAll(".fc-phases i"), labs = work.querySelectorAll(".fc-phases span");
    for (var s = 0; s < c.steps.length; s++) {
      ph.textContent = c.steps[s][0];
      txt.textContent = c.steps[s][1];
      bars[s].classList.add("on");
      labs.forEach(function (l, n) { l.innerHTML = n === s ? "<b>" + l.textContent + "</b>" : l.textContent; });
      await A.wait(1800);
    }
    bars[4].classList.add("on");
    await A.wait(300);

    var res = MC.h('<div class="fc-card fc-res fc-in"><div class="fc-row"><span class="ttl">Patch ready for review</span><span class="fc-chip stroke ok">' + ic("checkCircleFill") + 'Ready</span>' +
      '<span class="fc-grow"></span><span class="fc-chip">' + esc(c.job) + "</span></div>" +
      '<p class="why">' + esc(c.why) + '</p><p class="by">Summary reported by ' + c.agentName + "</p>" +
      codeCard(c.file.split("/").pop(), c.line, c.diff) +
      '<div class="tests">' + ic("flask") + '<b>Tests</b><span class="mono fc-ell fc-grow" style="font-size:11.5px">' + esc(c.cmd) + '</span><span class="fc-chip stroke ok pass"><span class="dot"></span>' + c.passed + "</span></div>" +
      '<div class="bot"><span class="fc-btn lg pri apply">' + ic("checkCircleFill") + '<span class="t">Apply reviewed patch</span></span><span class="fine">Nothing is pushed or posted without your approval.</span></div></div>');
    root.appendChild(res);
    show(res);
    work.classList.add("fc-gone");
    await A.wait(900);
    show($(res, ".pass"));
    await A.wait(3800);
    await A.still();
    var apply = $(res, ".apply");
    await A.press(apply);
    $(apply, ".t").textContent = "Patch applied";
    apply.classList.remove("pri");
    await A.wait(3000);
    A.hide();
    await A.wait(400);
  }

  /* ---------- Wiring ---------- */
  var ROWS = [
    { id: "review-ai", scene: sceneReview, cases: REVIEWS },
    { id: "fix-all", scene: sceneFixAll, cases: FIXALL },
    { id: "red-ci", scene: sceneCI, cases: CI }
  ];
  var seek = (function () {
    var raw = new URLSearchParams(location.search).get("features-c");
    if (!raw) return null;
    var p = raw.split(":");
    return { row: p[0], index: Number(p[1] || 0), at: p[2] === "still" ? null : Number(p[2] || 0), still: p[2] === "still" };
  })();

  function init() {
    ROWS.forEach(function (row) {
      var stage = document.querySelector('.feat-stage[data-feat="' + row.id + '"]');
      if (!stage) return;
      var canvas = mount(stage);
      var scene = $(canvas, ".fc-scene");
      var n = -1;
      var pick = function () { n = (n + 1) % row.cases.length; return row.cases[n]; };
      if (seek && seek.row === row.id) {
        var c = row.cases[seek.index % row.cases.length];
        canvas.classList.add("fc-seek");
        row.scene(runner(null, canvas, { at: seek.at, still: seek.still }), c, scene).catch(function (e) { console.error(e); });
        var jump = function () { scrollTo({ top: stage.getBoundingClientRect().top + scrollY - (innerHeight - stage.offsetHeight) / 2, behavior: "instant" }); };
        jump();
        setTimeout(jump, 400);
        setTimeout(jump, 1500);
        return;
      }
      MC.loop(canvas, function (ctx) { return row.scene(runner(ctx, canvas, null), pick(), scene); }, {
        still: function () { row.scene(runner(null, canvas, { still: true }), row.cases[0], scene).catch(function () {}); }
      });
    });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})();
