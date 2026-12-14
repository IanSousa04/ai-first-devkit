MODE: plan
Gate: yes (approval here unlocks commit)

Do:
1. Agent devkit-reviewer (model opus if flags db|sensitive or size L). Give it: repo root, plan.md path, flags. It reviews ONLY the diff (`git diff`, `git diff --cached`, untracked files from `git status --porcelain`).
2. flags has sensitive → also run /security-review.
Out: $TASK/review.md (pt-BR):
| # | severidade (bloqueante/importante/sugestão) | path:line | problema | correção |
Chat (pt-BR ≤6 lines): counts by severity.
- Blocking or important items → next is review-fix (no gate yet).
- None → `DK await review`, STOP.
