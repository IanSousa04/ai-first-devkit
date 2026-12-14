MODE: plan
Gate: yes

In: spec.md acceptance criteria (or plan.md for bugs), changes.md.
Out: $TASK/test-plan.md (pt-BR):
| # | fluxo / caso-limite | dispositivo (desktop/celular) | como verificar | esperado |
Then ## Carga: needed? why? (only if flags has db or perf risk). If yes: data volume, marker `__devkit_test__`, cleanup check (row counts before/after).
Chat (pt-BR ≤5 lines). `DK await test-plan`. STOP.
