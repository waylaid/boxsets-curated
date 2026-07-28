#!/usr/bin/env python3
"""Place an export from the app into this feed.

The app's debug-only "Export for Curated Feed" writes one file containing both the
index entry and the album list. This drops each into the right place:

    ./add-set.py ~/Downloads/krautrock-essentials.export.json

Then edit the new entry in index.json to add description, category, curatorID and
source — the app can't know those. Commit and push; GitHub Pages does the rest.
"""
import json
import pathlib
import sys
from datetime import date

HERE = pathlib.Path(__file__).parent

# The order fields appear in an index entry. Purely cosmetic — JSON key order means
# nothing — but this file is edited by hand, and the app's export writes keys
# alphabetically, which reads badly next to hand-written entries. Anything not listed
# is appended afterwards, so an unknown field is never silently dropped.
FIELD_ORDER = [
    "id",
    "name",
    "description",
    "category",
    "year",
    "curatorID",
    "source",
    "albumCount",
    "coverArtworkURLs",
]


# Fields that belong to whoever edits index.json. Once set by hand they are never
# overwritten by a re-export, only filled in when absent.
HAND_OWNED = ["category", "name", "description"]


def ordered(entry: dict) -> dict:
    known = {k: entry[k] for k in FIELD_ORDER if k in entry}
    rest = {k: v for k, v in entry.items() if k not in FIELD_ORDER}
    return {**known, **rest}


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 1

    export = json.loads(pathlib.Path(sys.argv[1]).read_text())
    entry, set_file = export["indexEntry"], export["set"]
    set_id = entry["id"]

    # The album list goes straight in.
    sets_dir = HERE / "sets"
    sets_dir.mkdir(exist_ok=True)
    (sets_dir / f"{set_id}.json").write_text(json.dumps(set_file, indent=2) + "\n")

    # The index entry replaces any existing one with the same id, so re-exporting a
    # set updates it in place rather than duplicating it.
    index_path = HERE / "index.json"
    index = json.loads(index_path.read_text())
    existing = next((s for s in index["sets"] if s["id"] == set_id), {})
    # Keep hand-added fields the app can't know — re-exporting a set to pick up an
    # album change shouldn't wipe the description or curator you wrote.
    fresh = {k: v for k, v in entry.items() if v is not None}
    # The app always exports category "curated" — it has no idea a set is a published
    # year-end list. Without this, re-exporting a Best Of would silently flip it back and
    # drop it out of the Best Ofs list, with nothing on screen to explain why.
    for hand_owned in HAND_OWNED:
        if hand_owned in existing:
            fresh.pop(hand_owned, None)
    merged = {**existing, **fresh}
    index["sets"] = [ordered(s) for s in index["sets"] if s["id"] != set_id]
    index["sets"].append(ordered(merged))
    index["updated"] = date.today().isoformat()
    index_path.write_text(json.dumps(index, indent=2) + "\n")

    missing = [a["title"] for a in set_file["albums"] if not a.get("id")]
    print(f"{set_id}: {len(set_file['albums'])} albums -> sets/{set_id}.json")
    if missing:
        print(f"  {len(missing)} without a catalog id (will fall back to search):")
        for title in missing:
            print(f"    - {title}")
    if existing:
        print("\nUpdated in place. Hand-edited name / description / category kept.")
    else:
        print("\nNow edit index.json:")
        print("  curated  — add description, curatorID")
        print("  Best Of  — add description, source {name,url}, year,")
        print("             set category to \"year-end\", and leave curatorID out")
    return 0


if __name__ == "__main__":
    sys.exit(main())
