#!/bin/bash
# Publish the feed: check, commit, push, and confirm it actually went live.
#
#     ./publish.sh "Add the Guardian's best albums of 2026"
#
# The checks are the point. This repo is public and the app has no way to report a
# problem back — a broken feed just shows an empty list, and a dead source link just
# does nothing. Both have happened already.
set -u
cd "$(dirname "$0")" || exit 1

PAGES="https://waylaid.github.io/boxsets-curated"

if [ $# -lt 1 ]; then
    echo "usage: ./publish.sh \"commit message\""
    exit 1
fi

if [ -z "$(git status --porcelain)" ]; then
    echo "Nothing to publish — no changes."
    exit 0
fi

echo "Changes to publish:"
git status --short
echo

# --- Check ---------------------------------------------------------------------------
# Malformed JSON breaks the whole feed, not just the new set: the app can't decode the
# index at all, so every set disappears from browsing.
python3 - <<'PY' || exit 1
import json, pathlib, sys

fail = []
index = pathlib.Path("index.json")
try:
    data = json.loads(index.read_text())
except json.JSONDecodeError as error:
    print(f"✗ index.json is not valid JSON: {error}")
    sys.exit(1)

curators = data.get("curators") or {}
seen = set()

# Sections the app's hub lists. A set whose category matches none of them appears
# nowhere. With no "sections" list the app shows Best Ofs (year-end) alone.
sections = data.get("sections")
section_ids = {"year-end"} if sections is None else set()
for section in sections or []:
    if not section.get("id") or not section.get("title"):
        fail.append(f"section {section}: needs both id and title")
    elif section["id"] in section_ids:
        fail.append(f"section {section['id']}: duplicate id")
    else:
        section_ids.add(section["id"])

for entry in data.get("sets", []):
    set_id = entry.get("id", "<no id>")

    if set_id in seen:
        fail.append(f"{set_id}: duplicate id")
    seen.add(set_id)

    if entry.get("category") not in section_ids:
        # A warning, not a failure: parking a set out of sight is a fair thing to do.
        print(f"  warning: {set_id} has category '{entry.get('category')}', which isn't a section — it won't appear in the app")

    # The per-set file is what the app fetches when the set is opened. Without it the
    # set browses fine and then opens empty.
    path = pathlib.Path("sets") / f"{set_id}.json"
    if not path.exists():
        fail.append(f"{set_id}: missing sets/{set_id}.json")
    else:
        try:
            albums = json.loads(path.read_text()).get("albums", [])
        except json.JSONDecodeError as error:
            fail.append(f"{set_id}: sets/{set_id}.json is not valid JSON: {error}")
            albums = None
        if albums is not None:
            count = entry.get("albumCount")
            if count is not None and count != len(albums):
                fail.append(f"{set_id}: albumCount {count} but {len(albums)} albums in the file")

    if entry.get("category") == "year-end":
        # A published list must credit and link to where it came from.
        source = entry.get("source")
        if not isinstance(source, dict):
            fail.append(f"{set_id}: year-end set needs a source object")
        elif not source.get("name") or not source.get("url"):
            fail.append(f"{set_id}: source needs both name and url")
        if entry.get("curatorID"):
            fail.append(f"{set_id}: year-end set has curatorID — it would print 'Curated by'")
        if not isinstance(entry.get("year"), int):
            fail.append(f"{set_id}: year must be a number")
    elif entry.get("curatorID") and entry["curatorID"] not in curators:
        fail.append(f"{set_id}: curatorID '{entry['curatorID']}' isn't in curators")

    if not entry.get("description"):
        print(f"  warning: {set_id} has no description — its row shows only the album count")

if fail:
    print("\n".join(f"✗ {problem}" for problem in fail))
    sys.exit(1)
print("✓ index.json and set files check out")
PY

# Source URLs are checked separately: a 404 is worth stopping for, but a publication
# being briefly unreachable is not a reason to block a push.
python3 -c "
import json
for s in json.load(open('index.json')).get('sets', []):
    url = (s.get('source') or {}).get('url')
    if url: print(f\"{s['id']} {url}\")
" | while read -r set_id url; do
    code=$(curl -s -o /dev/null -m 15 -w "%{http_code}" -L "$url")
    case "$code" in
        200) echo "✓ $set_id source URL ok" ;;
        000) echo "  warning: $set_id source URL didn't respond — check your connection" ;;
        *)   echo "✗ $set_id source URL returned HTTP $code — $url"
             echo "  Fix it, or push by hand if you're sure."
             exit 1 ;;
    esac
done || exit 1

# --- Publish -------------------------------------------------------------------------
# add -A, not commit -a: add-set.py creates new files in sets/, which -a would skip.
git add -A || exit 1
git commit -q -m "$1" || exit 1
git push -q origin main || exit 1
echo "✓ pushed $(git log --oneline -1)"

# --- Confirm -------------------------------------------------------------------------
# Pages rebuilds a minute or so after the push, so a push is not proof it's live.
local_updated=$(python3 -c "import json;print(json.load(open('index.json'))['updated'])")
local_count=$(python3 -c "import json;print(len(json.load(open('index.json'))['sets']))")
echo -n "Waiting for GitHub Pages"
for _ in $(seq 1 15); do
    sleep 10
    live=$(curl -s -m 15 -H 'Cache-Control: no-cache' "$PAGES/index.json" |
        python3 -c "import sys,json;d=json.load(sys.stdin);print(d['updated'],len(d['sets']))" 2>/dev/null)
    if [ "$live" = "$local_updated $local_count" ]; then
        echo
        echo "✓ live at $PAGES/index.json"
        echo "  The app caches the index, so give it a moment on the phone."
        exit 0
    fi
    echo -n "."
done
echo
echo "  Pushed, but Pages hasn't served the new file yet after 2.5 minutes."
echo "  Usually just slow — check $PAGES/index.json in a browser."
