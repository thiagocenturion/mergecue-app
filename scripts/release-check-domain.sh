#!/usr/bin/env bash
# Checks that the domain of an https address exists, so nobody else can register it after the app trusts it (S2-H2).
# Called by release.sh. Usage: scripts/release-check-domain.sh https://mergecue.app/version.json
#
# Only a leading "www." is dropped: going further up would end at a public suffix such as com.br, which always exists.
# No answer from DNS (offline, a timeout) counts as a failure, never as a registered domain.
set -euo pipefail

address="${1:?usage: scripts/release-check-domain.sh https://domain/path}"
[[ "$address" == https://* ]] || { echo "error: $address is not an https address" >&2; exit 1; }
host="${address#https://}"; host="${host%%/*}"
domain="${host#www.}"

answer="$(dig +time=5 +tries=2 NS "$domain" 2>/dev/null || true)"
status="$(sed -n 's/.*status: \([A-Z]*\),.*/\1/p' <<< "$answer" | head -1)"
case "$status" in
    NOERROR) ;;
    NXDOMAIN) echo "error: $domain isn't registered" >&2; exit 1 ;;
    *) echo "error: couldn't check whether $domain is registered (${status:-no answer from DNS; is this Mac offline?})" >&2; exit 1 ;;
esac
# A registered name has name servers. One below it (app.example.com) may not have its own.
if [[ "$domain" != *.*.* ]] && ! grep -qE '^[^;].*[[:space:]]NS[[:space:]]' <<< "$answer"; then
    echo "error: $domain has no name servers, so it doesn't look registered" >&2; exit 1
fi
echo "  ok: $address ($domain exists; check that it is yours)"
