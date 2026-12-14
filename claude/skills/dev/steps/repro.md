MODE: plan
Gate: yes

In: demand, cards + map sections, lessons.md. Read code only via outline/refs/ranges.
Do:
1. Find root cause: locate code (`path:line`), explain the failing path in ≤5 lines.
2. If reproducible by a command or test: write the exact steps (scratch/repro files only in $TASK).
3. Mini plan: files to change (path + 1 line), regression test to add, risk.
Out: $TASK/plan.md (pt-BR, ≤25 lines): ## Causa, ## Reprodução, ## Correção, ## Teste de regressão.
Root cause uncertain → say so, propose `DK set route` with refine>plan instead.
Chat (pt-BR ≤6 lines). `DK await repro`. STOP.
