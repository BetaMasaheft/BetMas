# Experimental — decouple labels bake from app publish

**Branch:** `exp/catalogs-bake-decouple` (worktree `BetMas/.worktrees/catalogs-bake-decouple`)  
**Status:** scaffolding only — does not change default `release-expanded` path yet.  
**Related:** Debake Mode E / Arm A (`BetMasWeb` oracle); Path A local bake remains valid for correctness.

## Problem

App image `RUN generate_artifacts.xq` embeds a multi-hour labels census in every `release-expanded` publish. Merge cadence + `cancel-in-progress` starves publishes. Almost every **data** change dirties labels (filtering data won’t help); most **app** publishes do not need a rebake.

## Target shape

```
betmas-data  +  BetMasWeb (label rules)
        →  catalogs bake job
        →  betmas-catalogs image  (labels.xml + institutions.xml in /db/apps/catalogs/)
        →  app image FROM catalogs (+ GENERATE_FILE=skip-…)  OR  still FROM data + full generate
```

Runtime serve path unchanged: `/db/apps/catalogs/labels.xml`.

## This branch

| Piece | Role |
| --- | --- |
| `docker/catalogs-bake.Dockerfile` | Data + Web + `generate_artifacts.xq` → `betmas-catalogs` |
| `.github/workflows/bake-catalogs.yml` | `workflow_dispatch` only; `cancel-in-progress: false`; tags `…/betmas-catalogs:exp*` |
| `scripts/catalogs/skip-generate-if-present.xq` | App stub: fail if bake missing |
| `docker/app.Dockerfile` | `GENERATE_FILE` build-arg (default = full generate) |

### Manual app reuse (after a bake)

```bash
docker build -f docker/app.Dockerfile -t betamasaheft:from-catalogs \
  --build-arg BETMAS_DATA_IMAGE=ghcr.io/betamasaheft/betmas-catalogs:exp \
  --build-arg GENERATE_FILE=skip-generate-if-present.xq \
  .
```

Default app build unchanged (still bakes in-image).

## Not in this branch yet

- Thin xar/OCI with only XML files (smaller than a data-sized catalogs image)
- Auto-trigger bake on data image success / Web catalog path changes
- Flip `docker-build.yml` default to catalogs base
- Mode E oracle (BetMasWeb) against forced `record-label`

## Next experiments

1. Dispatch `Bake Catalogs` once; record wall-clock (cold/warm).  
2. Build app with skip stub from that tag; smoke Path A sentinels / `artifactReady`.  
3. If good: wire data→bake trigger; then optional app publish input `use_catalogs_base`.  
4. Later: export labels to xar so app does not FROM a full data clone.
