MODE: exec

In: test-plan.md (or, without it, acceptance criteria / regression test from plan.md).
Do:
1. Automated tests: run only those related to changes.md; show failures only.
2. Browser cases: use Playwright/browser tools. Prefer accessibility snapshot / page text over screenshots; screenshot only for visual checks. Desktop and mobile viewport (375x812).
3. Load test only if test-plan says so AND the DB is local/dev (never anything in prod_markers). Ask dev to confirm right before. Record row counts before; insert only rows marked `__devkit_test__`; delete them after; compare counts. Mismatch → STOP, report.
4. Do NOT fix anything here.
Out: $TASK/test-report.md (pt-BR):
| # | caso | resultado | evidência (cmd / path:line / passos) |
Then ## Falhas (steps to reproduce each).
Chat (pt-BR ≤6 lines). No failures → `DK set next` skips test-fix.
