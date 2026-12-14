MODE: plan
Gate: no

Goal: knowledge cards for legacy areas, so later steps (and later tasks) read a card instead of the code.
Areas: state `study_areas` (missing or stale cards from `DK cards`).

Per area (one devkit-explorer call per area; run independent areas in parallel):
1. Brief the explorer: area name, map section (paths, kw), demand in 1 line, stale files list if stale (update only what changed).
2. Explorer reads with: DK outline → DK refs → Read ranges. Never whole big files.
3. Explorer returns the card body (format below, ≤60 lines, facts only, every claim with path:line).
4. Write `<memory>/cards/<area>.md` (English), then `DK card-seal <area>`.

Card format:
```
area: <area>
files: <repo-relative paths the card summarizes, comma-separated, ≤15>
hashes:
updated:
purpose: <1-2 lines>
entry_points:
- path:line — what calls in
flow:
1. step — path:line
data:
- table/model/state touched — how
rules:
- hidden business rule — path:line
gotchas:
- side effect / coupling / magic value — path:line
tests: <existing test paths | none>
unknowns:
- what could not be confirmed
```
Chat (pt-BR ≤4 lines): areas studied, main risks found. Continue to next step.
