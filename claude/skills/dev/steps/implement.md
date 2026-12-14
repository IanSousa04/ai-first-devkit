MODE: exec

Gate check: state has approved_plan or approved_repro. Else STOP.
In: plan.md + files it lists (+ cards of their areas). Big files: outline, then edit by ranges. Need a file not listed → STOP, explain, ask (dev may say "aprovado" after you update plan.md).
Do:
1. Implement exactly the plan. Follow profile conventions and lessons.md.
2. Write the planned tests.
3. Create migration files if planned. Never run migrations, never commit, never push.
4. Run profile cmds that exist: cmd_build, cmd_lint, cmd_typecheck, cmd_test. Show only failures (last ≤30 lines). Fix and rerun. After 3 failed rounds → STOP and report.
Out: $TASK/changes.md (path — 1 line each) + `DK set implemented yes`.
Chat (pt-BR ≤8 lines): what changed, checks result. Continue to next step.
