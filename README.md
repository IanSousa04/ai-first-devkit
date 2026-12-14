# ai-first-devkit

Kit para o **Claude Code** que conduz correções e funcionalidades em etapas de **planejamento** e **execução**, com aprovação sua entre elas.

- **Adaptativo:** monta só as etapas que cada demanda precisa. Um bug pequeno não passa por protótipo.
- **Econômico em tokens:** guarda uma memória por projeto (fora do repositório) para não reler tudo a cada demanda.
- **Seguro:** hooks impedem migrations, commit sem revisão, push sem aprovação, push --force e acesso a produção.
- **Em pt-BR:** toda a conversa com você é em português.

> Requisitos: Windows (PowerShell 5.1+), Git e Claude Code. O GitHub CLI (`gh`) é opcional, só para abrir o PR.

---

## Instalação

### Pelo agente (recomendado)

No Claude Code, envie:

```
Instale o devkit: https://github.com/IanSousa04/ai-first-devkit
```

O agente segue o [INSTALL.md](INSTALL.md):
1. confere os requisitos;
2. baixa o kit para `~/.devkit/src/ai-first-devkit`;
3. instala;
4. verifica a instalação;
5. mostra um passo a passo curto para começar.

### Manual

```powershell
git clone https://github.com/IanSousa04/ai-first-devkit.git "$HOME\.devkit\src\ai-first-devkit"
```

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\.devkit\src\ai-first-devkit\install.ps1"
```

### O que a instalação altera

Somente o seu `~/.claude`:
- a skill `/dev`;
- 2 agentes (`devkit-explorer` e `devkit-reviewer`);
- os hooks em `hooks/devkit/`;
- um bloco marcado no `CLAUDE.md`, com a regra de responder em pt-BR;
- 4 hooks registrados no `settings.json`, preservando o que já existe e salvando um backup em `settings.json.devkit-bak`.

**Nenhum projeto é alterado na instalação.**

---

## Primeiros passos

1. Abra uma **nova** sessão do Claude Code dentro do repositório do projeto.
2. `/dev init`: cria a memória do projeto (stack, comandos, convenções, áreas do código e marcadores de produção). Revise o resumo e confirme.
3. `/dev <demanda>`, por exemplo `/dev adicionar filtro por data no relatório de vendas`.
4. Em cada etapa com aprovação, responda exatamente **`aprovado`** ou envie ajustes.

| Comando | O que faz |
|---|---|
| `/dev init` | Cria ou atualiza a memória do projeto |
| `/dev <demanda>` | Começa uma demanda |
| `/dev continuar` | Retoma a demanda ativa, inclusive em outra sessão |
| `/dev status` | Mostra a demanda ativa e a próxima etapa |
| `/dev help` | Ajuda rápida no chat |

---

## Como funciona

### Rotas: as etapas mudam conforme a demanda

| Demanda | Etapas |
|---|---|
| Bug pequeno, sem banco | repro → implement → review → pr |
| Bug médio/grande ou de causa incerta | refine → plan → implement → testes → review → pr |
| Feature sem tela nova | requirements → plan → implement → testes → review → pr |
| Feature com tela nova | refine → requirements → prototype → plan → implement → testes → review → pr |
| Refatoração | plan → implement → test-run → review → pr |
| Ajuste visual | (prototype) → implement → test-run → review → pr |

"Testes" = plano de testes → execução → correções. Regras que valem em qualquer rota:
- **toca banco:** migrations idempotentes com rollback e revisão das migrations;
- **área sensível** (auth, pagamento, dados pessoais): `/security-review`;
- **demanda grande:** mantém refinamento e requisitos.

### Planejamento x execução (aplicado pelos hooks)

| Regra | Planejamento | Execução | Sempre |
|---|---|---|---|
| Editar código do projeto | bloqueado | permitido | |
| git commit / push / merge / reset… | bloqueado | commit só após aprovar a revisão; push e PR só após aprovar o PR | |
| Rodar migrations | bloqueado | bloqueado (quem roda é você) | |
| `push --force`, `--no-verify` | | | bloqueado |
| Comandos com marcadores de produção do perfil | | | bloqueado |

**Aprovações:** só valem quando **você** digita `aprovado`. Um hook registra a aprovação; o agente não consegue se autoaprovar.

### Onde ficam os arquivos

**Documentos da demanda**, dentro do projeto, em `_devkit-temp/<demanda>/`: ideia, requisitos, plano, testes, revisão, texto do PR e protótipo.
- É visível em qualquer editor e aparece no `git status` como `?? _devkit-temp/`.
- **Nunca é commitada:** um hook `pre-commit` local (em `.git/hooks`, não versionado) recusa commits com ela, inclusive os seus. Se o projeto já tinha um `pre-commit`, ele continua rodando.
- No fim da demanda, o `/dev` pergunta se pode apagá-la.

**Memória do projeto**, fora do repositório:

```
~/.devkit/projects/<projeto>-<hash>/
  profile.md     # stack, comandos, convenções, marcadores de produção (sem segredos)
  map.md         # áreas do código -> arquivos-chave
  decisions.md   # decisões aprovadas
  lessons.md     # suas correções, para o agente não repetir erros
  tasks/<demanda>/state.md   # estado e aprovações
```

O `<hash>` vem do `git remote`, então clones diferentes do mesmo repositório usam a mesma memória. O mapa é atualizado só nas áreas que mudaram desde a última leitura.

### Economia de tokens

| Técnica | Status |
|---|---|
| Instruções internas em inglês telegráfico (lidas pelo agente) | adotada |
| Tudo o que você lê em pt-BR, com limite de linhas | adotada |
| `chave: valor` e tabelas em vez de JSON | adotada |
| Uma skill com etapas carregadas sob demanda | adotada |
| Perfil estável injetado no início da sessão (aproveita o cache) + mapa incremental | adotada |
| Exploração com subagente Haiku; revisão só do diff | adotada |
| Remoção automática de stop-words | **rejeitada**: remove "não", "só" e "sem", invertendo regras |

---

## Atualização

Antes de cada `/dev <demanda>`, o devkit consulta o GitHub. Se houver versão nova, mostra os commits e pergunta se você quer atualizar.
- **sim:** baixa e reinstala. Rode o `/dev <demanda>` de novo para usar a versão nova.
- **não:** não pergunta de novo pela mesma versão.
- **Sem internet:** segue sem perguntar.

Para atualizar à mão:

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\.claude\hooks\devkit\devkit.ps1" update
```

## Desinstalação

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\.devkit\src\ai-first-devkit\uninstall.ps1"
```

Remove o que foi instalado no `~/.claude` e mantém a memória dos projetos em `~/.devkit`. Para remover tudo, apague também a pasta `~/.devkit`.

## Limitações conhecidas

- Os scripts são PowerShell, então o kit funciona só no Windows.
- No planejamento, escritas feitas via shell (`echo > arquivo`) não são bloqueadas; só as ferramentas de edição.
- Os padrões de migration cobrem as ferramentas mais comuns. Outras podem ser adicionadas em `migrate_markers` no `profile.md`.
- Em projetos com `core.hooksPath` (ex.: husky), o hook `pre-commit` local não é instalado; só o guard do agente protege a pasta temporária.

## Desenvolvimento

```powershell
powershell -ExecutionPolicy Bypass -File .\tests\run-tests.ps1
```

Os testes rodam o CLI, os hooks, o instalador e a atualização em pastas temporárias, sem tocar no seu `~/.claude`. A análise que originou o kit está em [docs/analise.md](docs/analise.md).

## Licença

MIT
