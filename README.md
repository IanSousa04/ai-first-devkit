# ai-first-devkit

Toolkit para o **Claude Code** que conduz correções e funcionalidades num repositório em etapas de **planejamento** e **execução**. Ele escolhe só as etapas que cada demanda precisa, guarda uma **memória por projeto fora do repositório** e gasta o mínimo de tokens.

- Conversa com o desenvolvedor sempre em **pt-BR**.
- Instala só na sua máquina (`~/.claude` e `~/.devkit`). No repositório do projeto, o devkit só cria a pasta temporária `_devkit-temp/` (visível, mas bloqueada para commit) e um hook `pre-commit` local em `.git/hooks`, que não é versionado.
- As regras de segurança são aplicadas por hooks, sem depender de o modelo obedecer.

## Instalação

Requisitos: Windows com PowerShell 5.1+, git e Claude Code. Para a etapa de PR, também o `gh` autenticado.

```powershell
git clone https://github.com/IanSousa04/ai-first-devkit.git C:\Dev\ai-first-devkit
```

```powershell
powershell -ExecutionPolicy Bypass -File C:\Dev\ai-first-devkit\install.ps1
```

O instalador:
- copia a skill `/dev`, os agentes e os hooks para `~/.claude`;
- acrescenta um bloco ao `~/.claude/CLAUDE.md` (regra de pt-BR);
- registra os hooks no `~/.claude/settings.json`, preservando o que já existe e salvando um backup em `settings.json.devkit-bak`.

Para atualizar: `git pull` e rodar o `install.ps1` de novo. Para remover: `uninstall.ps1`, que mantém a memória em `~/.devkit`.

## Uso

Dentro de um repositório, no Claude Code:

| Comando | O que faz |
|---|---|
| `/dev init` | Cria a memória do projeto (`profile.md` + `map.md`) e pede sua revisão. Rode uma vez por projeto. |
| `/dev <demanda>` | Classifica a demanda, monta a rota de etapas e para para você confirmar. |
| `aprovado` | Aprova a etapa que está aguardando. Precisa ser **exatamente** essa palavra. |
| `/dev continuar` | Retoma a demanda ativa, mesmo em outra sessão. |
| `/dev status` | Mostra o projeto, a demanda ativa e a próxima etapa. |

### Rotas (o passo a passo muda conforme a demanda)

| Demanda | Etapas |
|---|---|
| Bug pequeno, sem banco | repro → implement → review → pr |
| Bug médio/grande ou de causa incerta | refine → plan → implement → testes → review → pr |
| Feature sem UI nova | requirements → plan → implement → testes → review → pr |
| Feature com UI nova | refine → requirements → prototype → plan → implement → testes → review → pr |
| Refatoração | plan → implement → test-run → review → pr |
| Ajuste visual | (prototype) → implement → test-run → review → pr |

"Testes" = test-plan → test-run → test-fix. Regras que valem em qualquer rota:
- toca banco → migrations idempotentes com rollback e revisão das migrations;
- área sensível → `/security-review`;
- demanda grande → mantém refine e requirements.

### Planejamento x execução

Cada etapa declara `MODE: plan` ou `MODE: exec`, e o hook `guard` aplica:

| Regra | plan | exec | sempre |
|---|---|---|---|
| Editar arquivos do repositório | bloqueado | permitido | |
| git commit/push/merge/reset… | bloqueado | commit só após o gate `review`; push/PR só após o gate `pr` | |
| Rodar migrations | bloqueado | bloqueado (quem roda é você) | |
| `git push --force` | | | bloqueado |
| Comandos com `prod_markers` do perfil | | | bloqueado |
| Editar `state.md` à mão ou forjar aprovação | | | bloqueado |

As aprovações são gravadas pelo hook `UserPromptSubmit` **somente** quando você digita `aprovado`. O agente não consegue se autoaprovar.

## Pasta temporária da demanda (dentro do repositório)

Cada `/dev <demanda>` cria `<repo>/_devkit-temp/<slug>/`. Tudo o que a demanda produz fica ali, fácil de abrir no editor: `idea.md`, `spec.md`, `plan.md`, `test-*.md`, `review.md`, `pr.md` e `prototype/`.

- **Visível em qualquer ferramenta:** a pasta não é ignorada pelo git, então aparece no Explorer, no VS Code e no painel do app. No `git status` ela aparece como `?? _devkit-temp/`, o que é esperado.
- **Nunca commitada:** um hook `pre-commit` local (em `.git/hooks`, não versionado) recusa qualquer commit que contenha a pasta, inclusive os que você faz à mão. Se o repositório já tinha um `pre-commit`, ele é preservado e continua rodando depois do do devkit. Repositórios com `core.hooksPath` (ex.: husky) não recebem o hook; nesse caso só o guard protege.
- **Guard do agente:** bloqueia `git add -f`, `git add .`, `git add -A`, `--no-verify`, qualquer `git add` que cite `_devkit-temp` e alterações em `.git/hooks`.
- **Temporária:** um `LEIA-ME.md` dentro dela explica tudo isso. No fim da demanda, o `/dev` pergunta se pode apagá-la (`DK clean`).
- No modo plan, essa é a **única** pasta do repositório em que o agente pode escrever.

## Código legado: ler menos, lembrar mais

| Recurso | O que faz | Custo em tokens |
|---|---|---|
| `DK outline <arquivo>` | Lista classes, funções e métodos com a faixa de linhas, sem o corpo. Regex por linguagem: JS/TS, Python, C#/Java/Kotlin, PHP, SQL, Delphi/Pascal, VB, Go, Ruby, C/C++. | Só o resultado (poucas linhas) |
| `DK refs <símbolo> [pasta]` | Mostra quem usa o símbolo, agrupado por arquivo com as linhas (`--lines` mostra trechos). | Só o resultado |
| `DK hotspots` | Lista os maiores arquivos, as alterações em 2 anos e a cobertura de testes por área. Usado no `/dev init` para marcar áreas `legacy`. | Zero até alguém ler a saída |
| Fichas (`cards/<área>.md`) | Resumo de uma área legada: entradas, fluxo, regras escondidas e armadilhas, com `path:line`. Usa o hash dos arquivos resumidos: se um deles mudar, a ficha fica `stale` e é refeita, só ela. | Algumas centenas de tokens em vez de reler o código |
| Etapa `study` | Entra automaticamente quando a demanda toca uma área legada sem ficha válida. O explorer (Haiku) estuda a área e grava a ficha. | Paga uma vez por área |
| Guard de leitura | Bloqueia ler inteiro (`Read` sem `offset/limit`, `cat`, `Get-Content`) arquivo com mais de `read_max_lines` linhas (padrão 400), arquivos em `ignore_paths` e arquivos minificados. | Aplicado pelo hook |

Ordem de leitura que o agente segue: ficha → outline → refs → Grep → trecho.

Arquivos legados sem testes recebem **testes de caracterização** no plano, que fixam o comportamento atual antes da mudança.

Chaves do `profile.md`:
- `read_max_lines`: acima disso, ler o arquivo inteiro é bloqueado;
- `ignore_paths`: globs extras que nunca devem ser lidos;
- `legacy_paths`: globs das áreas legadas.

## Memória por projeto (fora do repositório)

```
~/.devkit/projects/<nome>-<hash>/
  profile.md     # stack, comandos, padrões, prod_markers (sem segredos) - injetado em toda sessão
  map.md         # área -> arquivos-chave + base_commit
  decisions.md   # decisões aprovadas
  lessons.md     # correções suas, para não repetir erros
  cards/<área>.md        # fichas de conhecimento de áreas legadas (com hash dos arquivos)
  tasks/<slug>/state.md  # estado e aprovações (controle; fica fora do repo para não ser editado)
```

- O `<hash>` vem do `git remote origin`, então dois clones do mesmo repositório usam a mesma memória.
- O `map.md` guarda o commit em que foi gerado. No `/dev`, um script lista os arquivos alterados desde então, e só essas áreas são reexploradas.
- A memória só é atualizada no fim de cada demanda. Assim o início do contexto fica estável e aproveita o cache de prompt.

## Economia de tokens: o que foi adotado

| Técnica | Status |
|---|---|
| Instruções internas em inglês telegráfico (o agente lê, você não) | adotada |
| Tudo o que você lê em pt-BR, com limite de linhas | adotada |
| `chave: valor` e tabelas em vez de JSON | adotada |
| Uma skill com etapas carregadas sob demanda | adotada |
| Perfil estável injetado no início (cache) + mapa incremental | adotada |
| Exploração com subagente Haiku; revisão só do diff | adotada |
| Remoção automática de stop-words | **rejeitada**: remove "não", "só", "sem" e inverte regras |

Para medir os textos do toolkit com o endpoint oficial de contagem de tokens:

```powershell
powershell -ExecutionPolicy Bypass -File $HOME\.claude\hooks\devkit\devkit.ps1 tokens $HOME\.claude\skills\dev\SKILL.md
```

Precisa de credencial da API Anthropic (`ant auth login` ou `ANTHROPIC_API_KEY`), separada da assinatura do Claude.

## Testes

```powershell
powershell -ExecutionPolicy Bypass -File C:\Dev\ai-first-devkit\tests\run-tests.ps1
```

Os testes rodam o CLI, os hooks e o instalador em pastas temporárias, sem tocar no seu `~/.claude`.

## Limitações conhecidas

- No modo plan, escritas feitas via shell (`echo > arquivo`) não são bloqueadas; só as ferramentas de edição.
- Os padrões de migration cobrem as ferramentas mais comuns. Outras devem ser adicionadas em `migrate_markers` no `profile.md`.
- Os scripts são PowerShell (Windows).

A análise que originou o toolkit está em [docs/analise.md](docs/analise.md).

## Licença

MIT
