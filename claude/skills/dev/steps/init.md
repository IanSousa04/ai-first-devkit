MODE: plan (writes only to memory dir)

1. `DK init` (creates memory dir; prints paths).
2. devkit-explorer: build profile + map. Rules for it: never read .env or secret files (only *.example; for .env list var names only); no values of secrets.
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
5. `DK set-base`.
6. Show dev (pt-BR, ≤10 lines): stack, commands found, prod_markers, gaps. Ask to confirm or fix. Apply fixes. Profile is loaded every session: keep it short and stable.
