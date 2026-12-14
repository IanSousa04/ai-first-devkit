MODE: plan
Gate: yes

In: spec.md (+ prototype/ if exists), profile, map sections of affected areas. Re-explore only where map is missing or stale.
Out: $TASK/plan.md (pt-BR, ≤60 lines):
## Arquivos
- path — change (1 line). Exact list: implement will not explore beyond it.
## Banco
none | minimal changes; each migration idempotent (IF NOT EXISTS / guards) + rollback. Never run them.
## Testes
- tests to write/update (path + case)
## Riscos
## Fora do escopo
Ambiguity → ≤3 questions, STOP before writing the plan.
Chat (pt-BR ≤8 lines). `DK await plan`. STOP.
