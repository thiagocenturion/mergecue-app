/* /thanks/: RevenueCat's Web Purchase Link redirects here after checkout with ?app_user_id=mc_...
   (docs/launch/release/payments.md §6). The code is read from the address in the browser and shown with a Copy
   button. Nothing is stored (no cookies, no storage) and nothing is sent anywhere. Owned by the Legal lane. */
(function () {
  "use strict";

  // Same rule as the app (LicenseRecord.isValidAppUserID): ASCII letters, digits, "_", "-", "."; 8 to 100 long.
  var VALID = /^[A-Za-z0-9_.-]{8,100}$/;

  function readCode() {
    try {
      var value = new URLSearchParams(window.location.search).get("app_user_id");
      value = (value || "").trim();
      return VALID.test(value) ? value : null;
    } catch (e) {
      return null;
    }
  }

  function copyWithSelection(node) {
    var range = document.createRange();
    range.selectNodeContents(node);
    var selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    var ok = false;
    try { ok = document.execCommand("copy"); } catch (e) { ok = false; }
    return ok;
  }

  function start() {
    var card = document.getElementById("code-card");
    var missing = document.getElementById("code-missing");
    var value = document.getElementById("license-code");
    var button = document.getElementById("copy-code");
    var status = document.getElementById("copy-status");
    var code = readCode();

    if (!code) {
      missing.hidden = false;
      return;
    }
    value.textContent = code;
    card.hidden = false;

    var resetTimer = null;
    function done(ok) {
      status.textContent = ok
        ? "Copied. Paste it in MergeCue, Settings, License on your other Mac."
        : "Couldn't copy. The code is selected: press Command-C.";
      button.textContent = ok ? "Copied" : "Copy";
      clearTimeout(resetTimer);
      resetTimer = setTimeout(function () { button.textContent = "Copy"; }, 2400);
    }

    button.addEventListener("click", function () {
      if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(code).then(
          function () { done(true); },
          function () { done(copyWithSelection(value)); }
        );
      } else {
        done(copyWithSelection(value));
      }
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", start);
  } else {
    start();
  }
})();
