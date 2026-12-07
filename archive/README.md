# Archiv historických sond a jednorázových experimentů

Tato složka obsahuje prokazatelně jednorázové historické diagnostické sondy a capture skripty z `tools/` a `experiments/`, které už nemají žádného aktivního volajícího v testech, CI, `.ps1` skriptech ani aktivní dokumentaci. Složka je přes [`archive/.gdignore`](.gdignore) vyňata z importu Godotu (a nemá vlastní `.gd.uid`).

Historická měření a studie v [`work/`](../work/) včetně `work/benchmarks/` zůstávají na svém místě beze změny.

## Obnovení nebo vytažení ze zdrojové revize

Referenční Git revize před archivací: `559a07f` (`maintenance/iv-tooling-performance`).

- **Vytažení původního souboru z revize `559a07f`** (včetně původního `.gd.uid`):

  ```powershell
  git checkout 559a07f -- tools/<skript>.gd tools/<skript>.gd.uid
  ```

- **Dočasné spuštění archivované sondy** (v izolovaném worktree): zkopíruj soubor zpět na původní cestu, spusť `Godot --headless --path . --import` a po použití změnu zahoď.

> Poznámka: Starší sondy, které pracovaly s vyřazeným HLOD v1 (`clump`, např. `tools/forest_hlod_probe.gd`), vyžadují pro běh původní v1 kód z revize `559a07f`.
