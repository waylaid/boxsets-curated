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
    index["sets"] = [s for s in index["sets"] if s["id"] != set_id]
    index["sets"].append({k: v for k, v in entry.items() if v is not None})
    index["updated"] = date.today().isoformat()
    index_path.write_text(json.dumps(index, indent=2) + "\n")

    missing = [a["title"] for a in set_file["albums"] if not a.get("id")]
    print(f"{set_id}: {len(set_file['albums'])} albums -> sets/{set_id}.json")
    if missing:
        print(f"  {len(missing)} without a catalog id (will fall back to search):")
        for title in missing:
            print(f"    - {title}")
    print("\nNow edit index.json to add description / category / curatorID / source.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
