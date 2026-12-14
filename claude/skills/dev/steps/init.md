MODE: plan (writes only to memory dir)

1. `DK init` (creates memory dir; prints paths).
2. Run `DK hotspots` (script, no tokens): largest files, churn, test coverage per area.
   devkit-explorer: build profile + map. Give it the hotspots output; it reads via DK outline / Read ranges, never whole big files. Rules for it: never read .env or secret files (only *.example; for .env list var names only); no values of secrets.
3. Write `<memory>/profile.md` (English, `key: value`, ≤60 lines):
```
name:
stack:
package_manager:
cmd_build:
cmd_lint:
cmd_typecheck:
cmd_test:
cmd_dev:
lint_file:        # per-file lint cmd with {file}, or none
lint_ext:         # e.g. .ts,.tsx
read_max_lines: 400   # Read without offset/limit is blocked above this
ignore_paths:     # extra globs never read (generated, vendored), comma-separated; defaults: node_modules/, vendor/, dist/, build/, *.min.js, lockfiles
legacy_paths:     # globs of legacy areas, comma-separated (from hotspots + dev)
db_engine:
migrations_dir:
migrate_markers:  # extra cmd fragments that run migrations, comma-separated
prod_markers:     # hostnames / env names / db names that must never be touched, comma-separated
branch_prefix:
commit_style:
pr_language: pt-BR
conventions:
- ...
forbidden:
- ...
```
Unknown → leave empty. Never invent commands.
4. Write `<memory>/map.md`:
```
base_commit: <filled by DK set-base>
## <area>
kw: <keywords>
- path — role (1 line)
```
Areas = modules/features. ≤8 files per area. Paths only, no code.
Add `legacy: yes` under an area when hotspots shows big files (> read_max_lines) and ~0% tests, or old patterns. Put those globs in profile legacy_paths.
Area names: lowercase a-z0-9- (they are also card names).
5. `DK set-base`.
6. Show dev (pt-BR, ≤10 lines): stack, commands found, prod_markers, gaps. Ask to confirm or fix. Apply fixes. Profile is loaded every session: keep it short and stable.
