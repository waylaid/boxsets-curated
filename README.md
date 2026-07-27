# Box Sets — curated feed

Static JSON served over GitHub Pages, consumed by the Box Sets iOS app
(`CuratedFeedService`). No backend: edit, commit, push.

## Layout

- `index.json` — every set's metadata. Fetched on launch, so keep it small.
- `sets/<id>.json` — one set's albums. Fetched only when that set is opened.

## index.json

```json
{
  "version": 1,
  "updated": "2026-07-27",
  "curators": {
    "jane-smith": {
      "name": "Jane Smith",
      "about": "Writes about music for Some Publication. Author of Some Book.",
      "url": "https://…",
      "imageURL": "https://…"
    }
  },
  "sets": [
    {
      "id": "guardian-2026",
      "name": "The 50 Best Albums of 2026",
      "description": "One line shown under the title.",
      "category": "year-end",
      "year": 2026,
      "curatorID": "jane-smith",
      "source": { "name": "The Guardian", "url": "https://…" },
      "coverArtworkURLs": ["…", "…", "…", "…"],
      "albumCount": 50
    }
  ]
}
```

- `id` — **stable forever**. It keys the per-set file. Never reuse an id for
  different content.
- `category` — `curated` or `year-end`.
- `curatorID` — key into the top-level `curators` map. Omit for the app's own
  sets. Curators live in one place rather than inline per set: a contributor may
  give several lists, and bios go stale — this way a change is one edit, not one
  per list. The app shows the curator's name and `about` on the set's page.
- `source` — required for published lists. Reproducing someone's editorial
  selection without crediting and linking to it is unfair and needlessly risky.
  Distinct from `curatorID`: `source` is where a published list came from,
  `curatorID` is a person who made one for you.
- `coverArtworkURLs` — up to four, for the browse mosaic. Their presence is what
  lets the browse screen render without resolving a single album.
- `version` — bump only on an incompatible change. Older apps ignore a feed
  newer than they understand rather than misreading it.

## sets/&lt;id&gt;.json

```json
{
  "id": "guardian-2026",
  "albums": [
    { "id": "1169245868", "title": "Migration", "artist": "Bonobo" }
  ]
}
```

`id` is the Apple Music **catalog** id. It is what makes importing fast — ids are
fetched 100 at a time in one request, where title+artist means one search per
album. Always include title and artist as well: a catalog id may not resolve in
every storefront, so the id is the fast path and the text is the fallback.

Generate these with the app's debug-only export rather than by hand — it resolves
each album to its catalog id for you.
