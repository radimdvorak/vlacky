# Archive of historical probes and one-off experiments

This folder contains demonstrably one-off historical diagnostic probes and capture scripts from `tools/` and `experiments/` that no longer have any active caller in the tests, CI, `.ps1` scripts or active documentation. The folder is excluded from the Godot import through [`archive/.gdignore`](.gdignore) (and has no `.gd.uid` of its own).

Historical measurements and studies in [`work/`](../work/), including `work/benchmarks/`, remain in place unchanged.

## Restoring or retrieving from a source revision

Reference Git revision before archiving: `559a07f` (`maintenance/iv-tooling-performance`).

- **Retrieving the original file from revision `559a07f`** (including the original `.gd.uid`):

  ```powershell
  git checkout 559a07f -- tools/<skript>.gd tools/<skript>.gd.uid
  ```

- **Temporary run of an archived probe** (in an isolated worktree): copy the file back to its original path, run `Godot --headless --path . --import`, and discard the change after use.

> Note: Older probes that worked with the retired HLOD v1 (`clump`, e.g. `tools/forest_hlod_probe.gd`) require the original v1 code from revision `559a07f` to run.
