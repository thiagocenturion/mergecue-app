#!/usr/bin/env python3
"""Fills the owner's details into a staged copy of the website (called by release-deploy.sh site), and into the app's
build settings (called by release.sh), so the site and the app can't disagree.

    release-fill-site.py <staged site folder> <details file>
    release-fill-site.py --app-settings <details file> <the owner's xcconfig>    prints an xcconfig

Either file of --app-settings may be missing.

The details file is config/site.local.conf; config/site.example.conf explains each line. Only the staged copy changes.
Details left empty stay as placeholders, which release-deploy.sh reports and refuses to publish.
"""
import html
import pathlib
import re
import sys

KEYS = {
    "site_url", "seller_name", "cnpj", "address", "city_state", "support_email", "privacy_email", "contact_email",
    "email_provider", "effective_date", "records_5_years_confirmed", "founder_promise_confirmed", "launch",
}

# What a free launch says instead (docs/launch/release/payments.md, section 7). The pricing section and its question are
# swapped with the versions kept in comments in index.html.
FREE_LAUNCH = {
    "index.html": [
        ('"description": "One account, menu bar inbox, copy-prompt handoff." },', '"description": "Every feature, free during the launch." }'),
        ("Free for one account, with 14 days of Pro. macOS 15", "Free with every feature during the launch. macOS 15"),
        ("one account free and as many as you like with Pro.", "as many accounts as you like."),
        ("Free for one account, with 14 days of Pro. Demo mode", "Free with every feature during the launch. Demo mode"),
        # Nothing is marked as paid while nothing is.
        ("Free: copy the prompt, then paste the findings back. With MCP (Pro), they come",
         "Without MCP: copy the prompt, then paste the findings back. With MCP, they come"),
        (' <span class="pro">Pro</span></h3>', "</h3>"),
        (' <span class="dc-pro">Pro</span></h3>', "</h3>"),
        ("With MCP <span>Pro</span></p>", "With MCP</p>"),
        ("<li>Fix all (Pro): one", "<li>Fix all: one"),
        ("Free connects one account; Pro connects any number, on all three.", "Connect any number of accounts, on all three."),
    ],
    "press/index.html": [
        ("one account on Free, any number on Pro.", "any number of accounts."),
        ("Free: one account, the inbox and the copy-prompt handoff. Pro: $6 a month or $48 a year, with unlimited accounts, "
         "the live MCP task loop, rules and Fix all feedback. Every download starts with 14 days of Pro, no card and no "
         "account. Founder license: Pro for life, $99 once, until January 26, 2027.",
         "MergeCue 1.0 is free with every feature during the launch. Pro arrives in an update in January: $6 a month or $48 "
         "a year, with a 14-day trial. Founder license: Pro for life, $99 once, for the first 30 days after that."),
    ],
    "help/license-and-billing.html": [
        ("Free stays useful forever. Pro is for handing review work to an agent every day. Every download starts with 14 days "
         "of Pro.",
         "MergeCue 1.0 is free with every feature during the launch, so there is nothing to buy yet and Settings has no "
         "License page. This is how it works once Pro arrives in an update."),
    ],
    "help/agents.html": [
        ("</span>, or the Free plan: the full prompt.", "</span>: the full prompt."),
        (' Fix all feedback is part of <a href="license-and-billing.html#plans">Pro</a>.', ""),
    ],
    "help/connect-github.html": [
        ('On Free you can connect one account; <a href="license-and-billing.html#plans">Pro</a> connects as many as you like '
         "across all three providers.",
         "You can connect as many accounts as you like, across all three providers."),
    ],
    "help/troubleshooting.html": [
        ('        <li><strong>Pro.</strong> Handing tasks over MCP is part of Pro. On Free, the handoff shows the full prompt '
         'instead, and you <a href="agents.html#paste">paste the answer back</a>.</li>\n', ""),
    ],
}


def fail(message):
    sys.exit(f"error: {message}")


def read_details(path):
    details = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        key, separator, value = (part.strip() for part in line.partition("="))
        if not separator or key not in KEYS:
            fail(f"{path}:{number}: expected one of the names in config/site.example.conf, then = and a value")
        details[key] = value
    for key in ("support_email", "privacy_email", "contact_email"):
        if details.get(key) and not re.fullmatch(r"[A-Za-z0-9._+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+", details[key]):
            fail(f"{path}: {key} is not an email address")
    details["site_url"] = details.get("site_url", "").rstrip("/")
    if details["site_url"] and not re.fullmatch(r"https://[a-z0-9-]+(\.[a-z0-9-]+)+", details["site_url"]):
        fail(f"{path}: site_url must look like https://mergecue.app")
    for key in ("records_5_years_confirmed", "founder_promise_confirmed"):
        if details.get(key, "") not in ("", "yes"):
            fail(f"{path}: {key} is either empty or yes")
    if details.get("launch", "") not in ("", "paid", "free"):
        fail(f"{path}: launch is either paid or free")
    return details


def fill(text, details):
    get = lambda key: details.get(key, "")
    support = get("support_email")

    def put(placeholder, value):
        nonlocal text
        if value:
            shown = html.escape(value, quote=True)
            text = text.replace(f'<span class="ph">[{placeholder}]</span>', shown).replace(f"[{placeholder}]", shown)

    def drop(placeholder):
        nonlocal text
        text = re.sub(rf'\s*<span class="ph">\[{re.escape(placeholder)}\]</span>', "", text)

    if get("cnpj").lower() == "none":
        chip = r'<span class="ph">\[CNPJ\]</span>'
        text = re.sub(rf",? registered in Brazil under {chip},? with its address at", ", with its address at", text)
        text = re.sub(rf"[ \t]*<dt>Registration</dt><dd>{chip}</dd>\n?", "", text)
    else:
        put("CNPJ", get("cnpj"))
    put("COMPANY LEGAL NAME", get("seller_name"))
    put("ADDRESS", get("address"))
    put("CITY, STATE", get("city_state"))
    put("EMAIL PROVIDER", get("email_provider"))
    put("EFFECTIVE DATE", get("effective_date"))
    put("DOMAIN", get("site_url").removeprefix("https://"))
    if get("records_5_years_confirmed"):
        drop("CONFIRM WITH ACCOUNTANT")
    if get("founder_promise_confirmed"):
        drop("OWNER: CONFIRM THIS COMMITMENT")
    for placeholder, mailbox, address in (
        ("SUPPORT EMAIL", "support", support),
        ("PRIVACY EMAIL", "privacy", get("privacy_email") or support),
        ("PRESS CONTACT", "hello", get("contact_email") or support),
    ):
        put(placeholder, address)
        if address:
            text = text.replace(f"{mailbox}@example.com", address)
    if get("site_url"):
        text = text.replace("https://example.com", get("site_url"))
    return text


def replace_once(pattern, replacement, text, page):
    """Copy changes over time: better no site than one with half of the old prices."""
    text, count = re.subn(pattern, lambda _: replacement, text, flags=re.S)
    if count != 1:
        fail(f"{page}: expected this text once, found it {count} times; update FREE_LAUNCH: {pattern[:80]}")
    return text


def make_free(site):
    for name, swaps in FREE_LAUNCH.items():
        page = site / name
        text = page.read_text(encoding="utf-8")
        for old, new in swaps:
            text = replace_once(re.escape(old), new, text, name)
        if name == "index.html":
            text = replace_once(r'\s*\{ "@type": "Offer", "name": "Pro",.*?\} \}(?=\s*\])', "", text, name)
            section = re.search(r"<!-- PRICING-FREE.*?(<section.*?</section>)\s*/PRICING-FREE -->", text, re.S)
            question = re.search(r"<!-- PRICING-FAQ.*?(<p>.*?</p>)\s*-->", text, re.S)
            if not section or not question:
                fail(f"{name}: no PRICING-FREE section or PRICING-FAQ line")
            text = replace_once(r"<!-- PRICING: .*?<!-- /PRICING -->", section.group(1), text, name)
            text = replace_once(r"<!-- PRICING-FAQ.*?-->\s*<p>.*?</p>", question.group(1), text, name)
        page.write_text(text, encoding="utf-8")


def app_settings(path, extra):
    """The release build's settings. Without a site address the app gets none: the project.yml default names a domain
    that has to belong to the owner before an app trusts it for updates (S2-H2)."""
    details = read_details(path) if path.is_file() else {}
    seller = details.get("seller_name", "")
    if re.search(r"[$\\\"]|//", seller):
        fail(f"{path}: seller_name can't contain $, a quote, a backslash or //")
    free = details.get("launch") == "free"
    licensing = ("MC_LICENSING_RC_PUBLIC_KEY", "MC_LICENSING_CHECKOUT_URL")
    given = extra.read_text(encoding="utf-8") if extra.is_file() else ""
    cut = re.search(r"^[ \t]*(MC_\w+)[ \t]*=[ \t]*https?://", given, re.M)
    if cut:
        fail(f"{extra}: {cut[1]} would be cut off after https:, because // starts a comment there. Write https:/$()/ instead")
    if path.is_file() and not free:
        missing = [key for key in licensing if not re.search(rf"^[ \t]*{key}[ \t]*=[ \t]*[^\s/]", given, re.M)]
        if missing:
            fail(f"{path} is a paid launch, but {extra} has no {' or '.join(missing)}: the site would sell Pro and the "
                 "app would not. Add them, or write launch = free")
    lines = ["// Written by scripts/release.sh. Don't edit: change config/site.local.conf instead.",
             "MC_WEBSITE_URL =", "MC_UPDATE_FEED_URL ="]
    if extra.is_file():
        lines.append(f'#include "{extra.resolve()}"')
    if details.get("site_url"):
        address = details["site_url"].replace("//", "/$()/")  # "//" starts a comment in an xcconfig
        lines += [f"MC_WEBSITE_URL = {address}", f"MC_UPDATE_FEED_URL = {address}/version.json"]
    if details.get("support_email"):
        lines.append(f"MC_SUPPORT_EMAIL = {details['support_email']}")
    if seller:
        lines.append(f"MC_COPYRIGHT_HOLDER = {seller.rstrip('.')}")  # the app adds ". All rights reserved."
    if free:
        lines += [f"{key} =" for key in licensing]
    print("\n".join(lines))


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--app-settings":
        return app_settings(pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]))
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    site, path = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    details = read_details(path)
    free = details.get("launch") == "free"
    if free:
        make_free(site)
    changed = 0
    for page in sorted(site.rglob("*")):
        if page.suffix not in (".html", ".xml", ".txt"):
            continue
        before = page.read_text(encoding="utf-8")
        after = fill(before, details)
        if after != before:
            page.write_text(after, encoding="utf-8")
            changed += 1
    empty = sorted(key for key in KEYS - {"privacy_email", "contact_email", "launch"} if not details.get(key))
    print(f"  ok: details from {path} filled into {changed} pages")
    print("  prices: " + ("free launch, nothing to buy" if free else "paid launch, with the 14-day trial"))
    if empty:
        print("  still empty there: " + ", ".join(empty))


main()
