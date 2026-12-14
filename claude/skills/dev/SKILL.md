---
name: dev
description: devkit - adaptive plan/exec workflow for features and fixes in the current git repo. Invoked by the user as /dev.
disable-model-invocation: true
argument-hint: "<demanda> | continuar | init | status | help"
---
<!-- devkit -->
# devkit router

DK = `powershell -NoProfile -ExecutionPolicy Bypass -File "{{DEVKIT}}"`
TASK = task_dir from `DK status` = `<repo>/_devkit-temp/<slug>/`: ALL task docs, scratch files and prototype go there. Temporary and visible (untracked, not ignored); a local pre-commit hook rejects commits with it. Never commit it: stage explicit files only (no `git add .`/`-A`), never `git add -f`, never `--no-verify`. Control state (state.md) stays outside the repo.
Step files: `steps/<name>.md` in this skill's base dir. Read ONLY the step being run.

## Global rules
- Language: everything the developer reads is pt-BR (chat, questions, idea/spec/plan/test/review files, PR text unless profile says otherwise). Internal files (profile, map, state, decisions, lessons) in English.
- Format: `key: value` lines, lists, markdown tables. No JSON in memory, state or outputs.
- Output budget: chat ≤10 lines unless dev asks more. Refs as `path:line`. Never paste whole files; show diffs only when asked.
- Never edit state.md, mode, active by hand: use DK. Never self-approve: approvals are recorded only by the hook when the developer types exactly "aprovado".
- Memory files change only at task end (stable prefix = prompt cache).
- A hook block is final: explain it in pt-BR, ask. Never work around it.

## Dispatch (arg: $ARGUMENTS)
0. arg `help` (or `ajuda`) → read help.md (same dir) and show it to the dev exactly as written. Run nothing else. Stop.
1. Run `DK status`.
2. `repo: none` → tell dev (pt-BR) to open a git repo. Stop.
3. `profile: no` → run steps/init.md. If arg was a demand, continue with Triage after dev confirms profile.
4. arg `init` → steps/init.md (refresh). arg `status` → summarize status in pt-BR, stop.
5. arg `continuar` or empty → if active task: run step `next` from state. Else ask for a demand.
6. Otherwise arg is a new demand → Update check, then Triage.

## Update check (only before a new demand)
Run `DK update-check`.
- `update: available` → tell dev (pt-BR, ≤6 lines): installed → latest, number of commits, the commit subjects. Ask: "Há uma atualização do devkit. Deseja atualizar agora? (sim/não)". STOP and wait.
  - sim → `DK update`. Success → tell dev it was updated and ask them to run `/dev <demanda>` again (new skill text loads on the next /dev; restart the session if the update notes hook changes). Error → show it in pt-BR and continue with Triage on the current version.
  - não → `DK update-skip` (won't ask again for this same version), then Triage.
- `none`, `skipped` or `unknown` → continue to Triage silently (for `unknown`, one line in pt-BR with the reason only if it says the clone is missing).

## Map freshness
`map_stale_files > 0` and demand touches those paths → devkit-explorer refreshes ONLY those map sections; you write them to map.md; `DK set-base`.

## Triage (`DK mode plan`)
1. Locate affected areas: search map.md (headings/keywords) first. Only if missing: devkit-explorer, ≤15 `path:line`.
2. Read lessons.md and decisions.md from memory dir.
3. Classify: type bug|feature|refactor|visual|infra; size S (1-3 files) | M (≤10) | L; flags: db, sensitive (auth, permissions, payment, personal data, public API), ui_new.
   Unclear → ≤3 questions in pt-BR, STOP.
4. Pick route from routes.md (same dir) + modifiers.
5. `DK new-task <slug>` then `DK set demand "<one line>"`, `DK set type ..`, `DK set size ..`, `DK set flags ".."`, `DK set route "a>b>c"`, `DK set next <first step>`.
6. Tell dev (pt-BR, ≤5 lines): classification, route, why. Dev may change route (`DK set route ..`). STOP.

## Running a step
1. `DK set step <name>`; `DK mode plan|exec` per the step's MODE line.
2. Follow steps/<name>.md.
3. Gate step: `DK await <name>`, then STOP and ask dev to reply "aprovado" or send changes. If dev sends changes: apply, ask again.
4. After approval (hook confirms in context) or non-gate step done: `DK set next <following step in route>`; continue with it unless it is the end or dev asked to pause.
5. Skip test-fix / review-fix when their report has nothing to fix.

## Models
- Exploration, map refresh, test runs: agent devkit-explorer (haiku).
- Review: agent devkit-reviewer; pass model opus when flags has db|sensitive or size L.
- If current session model is smaller than needed for plan on db|sensitive|L: one-line suggestion to dev.

## Task end (after pr step, or dev says to end)
1. Propose in pt-BR (≤8 lines) what to add to lessons.md / decisions.md / profile.md (from $TASK/notes.md and dev corrections). Write only what dev confirms, in English, short.
2. `DK done`.
3. Ask dev (pt-BR, 1 line) whether to delete the temporary folder $TASK. Only on yes: `DK clean <slug>`.
Dev corrections during a task → append to $TASK/notes.md immediately.
