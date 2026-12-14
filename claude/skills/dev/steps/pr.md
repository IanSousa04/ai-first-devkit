MODE: exec
Gate: yes (approval here unlocks push / PR)

Gate check: state has approved_review. Else STOP.
1. Draft (do not run yet):
   - branch: `<branch_prefix><slug>` (profile; default `feat/` or `fix/` by type)
   - commit message: profile commit_style
   - PR title + body (language: profile pr_language, default pt-BR): ## Mudanças, ## Migrations (files + how to run + rollback), ## Testado, ## Não testado, ## Pontos em aberto. Source: changes.md, test-report.md, review.md.
   Save body to $TASK/pr.md.
2. Chat (pt-BR): show branch, commit message, PR title; body path. `DK await pr`. STOP.
3. After approval: create branch, commit (only files in changes.md + planned tests/migrations; stage explicit paths only; never anything under _devkit-temp/), push, open PR (gh). Report PR URL.
4. Task end per SKILL.md.
