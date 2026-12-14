# devkit: installation guide for AI agents

You are a coding agent (Claude Code or similar). The developer sent you this repository URL and asked you to install devkit. Their request is the approval to install. Follow these steps exactly; talk to the developer in pt-BR.

## 1. Check requirements
- Windows with PowerShell 5.1+ (`$PSVersionTable.PSVersion`). Other OS: stop and tell the developer devkit currently supports Windows only.
- `git --version` works. Missing: stop and ask the developer to install Git for Windows.
- Claude Code installed (you are running in it). devkit installs into the user's Claude Code config (`~/.claude`).
- Optional: `gh auth status` (GitHub CLI) is only needed for the final PR step. If missing, just mention it at the end.

## 2. Get the code (outside any project)
Clone dir: `$HOME\.devkit\src\ai-first-devkit` (never inside a project repo).
- Dir exists and is a git clone of this repo → `git -C <dir> pull --ff-only`.
- Otherwise → `git clone <url> <dir>` (create `$HOME\.devkit\src` first).

## 3. Tell the developer what will change (one short message, pt-BR)
`install.ps1` (read it if you want to check) does only this:
- copies the `/dev` skill, 2 agents and hooks into `~/.claude`;
- appends a marked block to `~/.claude/CLAUDE.md` (reply in pt-BR);
- merges 4 hooks into `~/.claude/settings.json`, keeping everything else (backup: `settings.json.devkit-bak`);
- nothing is written to any project.

## 4. Install
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.devkit\src\ai-first-devkit\install.ps1"
```

## 5. Verify
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.claude\hooks\devkit\devkit.ps1" update-check
```
Expected: `update: none`. Also check that `~/.claude/skills/dev/SKILL.md` exists. Any error: show it to the developer and stop.

## 6. Finish
Do not run `/dev init` yourself and do not touch any project. Show the developer exactly this (pt-BR), nothing longer:

```
✅ devkit instalado.

Para começar:
1. Abra uma NOVA sessão do Claude Code dentro do repositório do seu projeto (os hooks só valem em sessões novas).
2. /dev init → cria a memória do projeto (uma vez por projeto). Revise o resumo e confirme.
3. /dev <sua demanda> → ex.: /dev corrigir erro ao salvar cliente
4. Em cada etapa, responda exatamente "aprovado" para seguir, ou envie ajustes.
5. /dev continuar retoma de onde parou · /dev help mostra a ajuda.
```
