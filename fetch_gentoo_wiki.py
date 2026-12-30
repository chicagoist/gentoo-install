#!/usr/bin/env python3
"""
$(expand('%:t'))
Author: $(USER)
Created: $(strftime(%Y-%m-%d))
Description: 
"""

import os
import re
import time
import mwparserfromhell
from playwright.sync_api import sync_playwright

HOST = "wiki.gentoo.org"
WIKI_BASE = "https://" + HOST
API_URL = WIKI_BASE + "/api.php"
OUTPUT_DIR = "gentoo_wiki_md"

# Skip translations (/ru, /de, /zh-cn, /pt-br)
LANG_SUFFIX_RE = re.compile(r"/[a-z]{2}(-[a-z]{2,4})?$", re.IGNORECASE)

# Real translation subpages use lowercase (/ru, /pt-br). A case-only match
# is a likely false positive (Wi-Fi, IO-AIO).
LANG_LOWERCASE_RE = re.compile(r"/[a-z]{2}(-[a-z]{2,4})?$")


def sanitize_filename(title: str) -> str:
    """Convert an article title to a safe file name."""
    clean = title.replace(":", "_").replace("/", "__")
    clean = re.sub(r'[\\*?:"<>|]', "", clean)
    return f"{clean}.md"


def clean_gentoo_wikitext(raw_text: str) -> str:
    """Convert Gentoo Wiki templates and wiki markup to clean Markdown."""
    wikicode = mwparserfromhell.parse(raw_text)

    # Go from the end of the list (inner nested templates to outer ones)
    for template in reversed(list(wikicode.filter_templates(recursive=True))):
        name = str(template.name).strip().lower()
        params = [str(p.value).strip() for p in template.params if not p.showkey]
        first_param = params[0] if params else ""

        try:
            if name in ("cmd", "c", "path", "file", "dir", "kernel", "kconfig") and first_param:
                wikicode.replace(template, f"`{first_param}`")
            elif name in ("note", "important", "warning", "tip") and first_param:
                wikicode.replace(template, f"\n> **{name.upper()}:** {first_param}\n")
            elif name == "code" and params:
                wikicode.replace(template, f"\n```text\n{params[-1]}\n```\n")
            elif name in ("use", "flag") and first_param:
                wikicode.replace(template, f'`USE="{first_param}"`')
            else:
                wikicode.remove(template)
        except ValueError:
            pass

    for link in list(wikicode.filter_wikilinks()):
        target = str(link.title).strip()
        try:
            if target.lower().startswith(("category:", "file:", "image:")):
                wikicode.remove(link)
                continue
            display = str(link.text).strip() if link.text else target
            wikicode.replace(link, display)
        except ValueError:
            pass

    text = str(wikicode)

    text = re.sub(r"^======\s*(.+?)\s*======$", r"###### \1", text, flags=re.M)
    text = re.sub(r"^=====\s*(.+?)\s*=====$", r"##### \1", text, flags=re.M)
    text = re.sub(r"^====\s*(.+?)\s*====$", r"#### \1", text, flags=re.M)
    text = re.sub(r"^===\s*(.+?)\s*===$", r"### \1", text, flags=re.M)
    text = re.sub(r"^==\s*(.+?)\s*==$", r"## \1", text, flags=re.M)

    text = re.sub(r"'''(.+?)'''", r"**\1**", text)
    text = re.sub(r"''(.+?)''", r"*\1*", text)

    text = re.sub(r"<syntaxhighlight[^>]*>(.*?)</syntaxhighlight>", r"\n```bash\n\1\n```\n", text, flags=re.S)
    text = re.sub(r"<pre>(.*?)</pre>", r"\n```\n\1\n```\n", text, flags=re.S)
    text = re.sub(r"^\*\s*", "- ", text, flags=re.M)
    text = re.sub(r"^#\s*", "1. ", text, flags=re.M)

    return re.sub(r"\n{3,}", "\n\n", text).strip()


def api_get_json(request_ctx, params: dict) -> dict:
    """Send a MediaWiki API request through the browser context with retries."""
    for attempt in range(4):
        try:
            resp = request_ctx.get(API_URL, params=params, timeout=30000)
            if resp.status == 429:
                wait = 15 * (attempt + 1)
                print(f"Rate limit (429). Waiting {wait} s...")
                time.sleep(wait)
                continue
            if resp.status != 200:
                print(f"Status {resp.status}: {resp.text()[:120]!r}")
                time.sleep(5)
                continue
            return resp.json()
        except Exception as e:
            print(f"Request error (attempt {attempt + 1}/4): {e}")
            time.sleep(5)
    return {}


def detect_target_namespaces(request_ctx) -> list[int]:
    """Find the IDs of the Main, Handbook and Project namespaces."""
    data = api_get_json(
        request_ctx,
        {"action": "query", "meta": "siteinfo", "siprop": "namespaces", "format": "json"},
    )
    ns_map = data.get("query", {}).get("namespaces", {})
    target_ids = [0]
    for ns_id_str, info in ns_map.items():
        ns_name = info.get("*", "").lower()
        if ns_name in ("handbook", "project"):
            target_ids.append(int(ns_id_str))
    return sorted(set(target_ids))


def main():
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        context = browser.new_context(
            user_agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        )
        page = context.new_page()

        print(f"Opening {WIKI_BASE}/wiki/Main_Page to pass the browser check...")
        page.goto(f"{WIKI_BASE}/wiki/Main_Page", wait_until="networkidle", timeout=60000)
        page.wait_for_timeout(5000)

        namespaces = detect_target_namespaces(context.request)
        print(f"API access OK! Target namespaces: {namespaces}\n")

        # 1. Collect English article titles
        all_titles = []
        lang_suspects = []
        for ns in namespaces:
            print(f"Collecting English article titles from namespace {ns}...")
            params = {
                "action": "query",
                "list": "allpages",
                "apnamespace": ns,
                "apfilterredir": "nonredirects",
                "aplimit": "max",
                "format": "json",
            }
            ns_count = 0
            while True:
                data = api_get_json(context.request, params)
                pages = data.get("query", {}).get("allpages", [])
                for item in pages:
                    t = item["title"]
                    if not LANG_SUFFIX_RE.search(t):
                        all_titles.append(t)
                        ns_count += 1
                    elif not LANG_LOWERCASE_RE.search(t):
                        lang_suspects.append(t)
                if "continue" in data:
                    params.update(data["continue"])
                    time.sleep(0.8)
                else:
                    break
            print(f"Found {ns_count} articles in namespace {ns}.")

        if lang_suspects:
            print(
                f"\nWarning: the translation filter skipped {len(lang_suspects)} articles "
                "that may be false positives (suffix not lowercase):"
            )
            for t in sorted(lang_suspects):
                print(f"  - {t}")

        # Skip already downloaded files (on restart)
        pending_titles = [
            t for t in all_titles
            if not os.path.exists(os.path.join(OUTPUT_DIR, sanitize_filename(t)))
        ]
        print(f"\nTotal found: {len(all_titles)} | Remaining to download: {len(pending_titles)}.")

        # 2. Batch download and convert to Markdown
        batch_size = 20
        for i in range(0, len(pending_titles), batch_size):
            batch = pending_titles[i : i + batch_size]
            params = {
                "action": "query",
                "prop": "revisions|categories",
                "rvprop": "content|timestamp",
                "rvslots": "main",
                "titles": "|".join(batch),
                "format": "json",
            }
            data = api_get_json(context.request, params)
            pages = data.get("query", {}).get("pages", {})

            for page_id, page_data in pages.items():
                if int(page_id) < 0:
                    continue
                title = page_data["title"]
                revs = page_data.get("revisions", [])
                if not revs:
                    continue

                raw_content = revs[0]["slots"]["main"]["*"]
                timestamp = revs[0]["timestamp"]
                cats = [c["title"].replace("Category:", "") for c in page_data.get("categories", [])]

                clean_md = clean_gentoo_wikitext(raw_content)
                if len(clean_md) < 100:
                    continue

                url = f"{WIKI_BASE}/wiki/{title.replace(' ', '_')}"
                safe_title = title.replace('"', "'")
                frontmatter = (
                    "---\n"
                    f'title: "{safe_title}"\n'
                    f'url: "{url}"\n'
                    f'updated: "{timestamp}"\n'
                    f"categories: {cats}\n"
                    "---\n\n"
                )

                filepath = os.path.join(OUTPUT_DIR, sanitize_filename(title))
                with open(filepath, "w", encoding="utf-8") as f:
                    f.write(frontmatter + f"# {title}\n\n" + clean_md)

            print(f"Processed: {min(i + batch_size, len(pending_titles))} / {len(pending_titles)}")
            time.sleep(2.0)

        browser.close()
    print(f"\nDone! All files saved in '{OUTPUT_DIR}/'.")


if __name__ == "__main__":
    main()

