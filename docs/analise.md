# Análise: fluxo "AI First" → toolkit de desenvolvimento (v2)

Base: os 8 prompts do arquivo `AI First.txt` (refinar → requisitos → protótipo → plano → implementar → testar → revisar → PR).

Requisitos desta versão:
- separar claramente planejamento e execução;
- toolkit adaptativo (o passo a passo muda conforme a demanda);
- menor gasto de tokens possível, usando **só técnicas comprovadas**;
- interação com o desenvolvedor **sempre em pt-BR**;
- toolkit **fora do repositório do projeto**, só na máquina do desenvolvedor, com **memória por projeto**.

---

## 1. Planejamento x Execução

### 1.1 Problemas no texto atual

| Etapa | Problema |
|---|---|
| 1, 2, 4 | São planejamento, mas nada impede o agente de editar arquivos. "Perguntar o ambíguo" aparece só em algumas. |
| 3 Protótipo | Gera arquivo, mas é validação descartável: falta dizer onde salvar e que o código do projeto não é tocado. |
| 5 Implementar | Não limita o escopo ao plano. Pede só build, sem lint, typecheck e testes. |
| 6 Testes | Mistura diagnóstico com correção. Manda criar e apagar dados sem dizer em qual banco nem pedir confirmação. |
| 7 Revisão | Mistura revisar com corrigir. Não tem revisão de segurança. |
| 8 PR | Faz push e abre PR sem conferir se as etapas anteriores foram aprovadas. |
| Geral | Cada etapa depende do histórico do chat: gasta tokens e se perde quando a sessão é reiniciada. |

### 1.2 Cabeçalho de modo (vai no início de toda etapa)

Escrito em inglês e em estilo telegráfico, porque o agente lê esse texto em toda execução (ver seção 2). A resposta ao desenvolvedor continua em pt-BR.

```
MODE: PLAN
- Read-only. No edit/create/delete in project. No state-changing cmds (migrations, git write, DB write).
- Allowed: read, search, read-only cmds.
- Write ONLY to $TASK/<file>.md.
- Ambiguity: list questions, STOP. Never assume.
- End: STOP, wait for "aprovado".
```

```
MODE: EXEC
- Input: $TASK/plan.md with status: approved. Otherwise STOP.
- Do only what plan lists. Deviation needed: STOP, explain, ask.
- Never without explicit request: commit, push, run migrations, touch non-local DB.
- End: update $TASK/state.md (done, cmds run, result).
```

`$TASK` é a pasta da demanda **fora do repositório** (seção 3). O cabeçalho é uma instrução; o que realmente impede a ação são o *Plan mode* (bloqueia edições) e os hooks (seção 3.5).

### 1.3 As etapas reescritas

O texto abaixo está em português para você ler. Dentro do toolkit, cada etapa fica em inglês telegráfico (exemplo na seção 2.3).

| # | Modo | Pedido | Saída |
|---|---|---|---|
| 1 Refinar | PLAN | Listar o que já existe e pode ser reaproveitado para [ideia] (arquivo:linha + 1 frase). Listar as perguntas sobre o que estiver ambíguo. Não propor solução. | `idea.md` |
| 2 Requisitos | PLAN | Classificar os requisitos funcionais e não funcionais em manter / melhorar / adicionar / remover, numerados e sem duplicidade, separando o que existe do que é novo, com critério de aceite testável em cada item novo. | `spec.md` |
| 3 Protótipo | PLAN (descartável) | HTML navegável em `$TASK/prototype/`, reutilizando o layout e o CSS do projeto, sem banco e sem tocar no código. | `prototype/` |
| 4 Plano | PLAN | Lista exata de arquivos; mudanças de banco mínimas com migrations idempotentes e rollback; testes a escrever; riscos; o que fica fora do escopo. | `plan.md` |
| 5 Implementar | EXEC | Implementar `plan.md` com os testes previstos. Rodar build, lint, typecheck e testes, mostrando só os erros. Sem commit e sem migrations. | código + `state.md` |
| 6a Plano de testes | PLAN | Fluxos e casos-limite (desktop e celular) a partir dos critérios de aceite. Dizer se precisa de teste de carga e por quê. | `test-plan.md` |
| 6b Testar | EXEC | Executar o plano de testes. Carga só em banco local/dev, com dados marcados, depois de confirmação; limpar e verificar o banco no fim. **Não corrigir:** só registrar. | `test-report.md` |
| 6c Corrigir | EXEC | Corrigir as falhas do relatório uma a uma e rodar de novo só os testes afetados. | código |
| 7a Revisar | PLAN | Revisar **só o diff**: código sem uso, regressões, complexidade, migrations, segurança e padrões, com severidade. | `review.md` |
| 7b Aplicar | EXEC | Corrigir os itens bloqueantes e importantes. Sugestões só se aprovadas. | código |
| 8 PR | EXEC | Conferir as aprovações em `state.md` (se faltar alguma, parar). Criar branch, commit e PR com mudanças, migrations, o que foi e não foi testado e pontos em aberto. | PR |

---

## 2. Técnicas de prompt para economizar tokens

### 2.1 Critério

Uma técnica entra no toolkit só se:
1. tiver base documentada; **e**
2. for medida no próprio toolkit: contagem de tokens antes e depois, com o endpoint `count_tokens` da API Anthropic e com `/context` e `/cost` no Claude Code; **e**
3. não piorar o resultado em 3 demandas de referência (bug P, feature P e feature com UI).

### 2.2 Avaliação das técnicas

| Técnica | O que se sabe | Decisão |
|---|---|---|
| **Instruções internas em inglês** | Os tokenizadores são mais eficientes em inglês. O mesmo texto em português costuma gerar mais tokens; o quanto varia por texto e deve ser medido. | **Adotar** para o que só o agente lê: skills, cabeçalhos de modo, `profile.md`, `map.md`, `state.md`. São lidos em toda execução, então o ganho se repete. |
| **pt-BR com o desenvolvedor** | Requisito. A saída custa ~5× a entrada (ex.: Opus 5.5 a US$ 4 / US$ 20 por milhão de tokens), então o que pesa é o **tamanho** da resposta, não o idioma. | **Adotar**: respostas, perguntas, `spec.md`, `plan.md`, `review.md` e `test-report.md` (o que você lê e aprova) em pt-BR, com limite de tamanho. |
| **Estilo telegráfico manual** | Tirar cortesia, repetição e frases de enchimento reduz tokens sem ambiguidade, se feito à mão. | **Adotar** nas instruções fixas, preservando negações, condições e limites. |
| **Remoção automática de stop-words** | A economia é pequena e o risco é alto: listas de stop-words incluem "not/não", "only/só", "no", "without/sem", "if/se". Tirar "não" de "não rode migrations" inverte a regra. Compressores como o LLMLingua funcionam, mas usam outro modelo e foram feitos para textos longos, não para regras críticas. | **Não adotar.** |
| **Evitar JSON** | JSON repete chaves e gasta tokens com aspas, chaves e vírgulas. Para os mesmos dados, `chave: valor`, listas e tabelas markdown usam menos tokens e o modelo lê igual. | **Adotar**: memória, estado e saídas em `chave: valor` ou tabela. JSON só onde um programa exige (entrada e saída de hooks, lidas por script e não pelo LLM). |
| **Prefixo estável (prompt caching)** | O Claude Code faz cache do início do contexto. Leitura em cache custa uma fração da entrada normal (ex.: US$ 0,20 contra US$ 4 no Opus 5.5). Qualquer byte alterado no prefixo invalida o cache dali em diante. | **Adotar**: CLAUDE.md global, perfil do projeto e skills mudam raramente. Atualizar a memória **no fim da demanda**, não durante. Nada de data ou hora no contexto fixo. |
| **Limitar a saída** | A saída é o token mais caro. | **Adotar**: "≤N linhas", "não repita o pedido", "mostre o diff, não o arquivo inteiro", "só erros". |
| **Referência no lugar de conteúdo** | `arquivo:linha` custa poucos tokens; colar código custa muito. | **Adotar** em todas as saídas de exploração e revisão. |
| **Abreviações próprias / códigos inventados** | Exigem uma legenda, que também custa, e o modelo pode interpretar errado. | **Não adotar**, exceto IDs óbvios no contexto (R1, F3). |
| **Exemplos (few-shot)** | Melhoram o formato, mas custam tokens em toda execução. | Só **1 exemplo curto** onde o formato importa (ex.: `state.md`). |

### 2.3 Exemplo: etapa 4 dentro do toolkit

```
MODE: PLAN
Goal: impl plan for $TASK/spec.md (+ prototype/ if exists).
Read: profile, map sections of affected areas only. Re-explore only if map stale.
Output $TASK/plan.md (pt-BR, ≤60 lines):
- files: exact paths + 1-line change each
- db: minimal changes; migrations idempotent + rollback; or "none"
- tests: list
- risks; out of scope
Ambiguity: ask ≤3 questions, STOP.
Reply to dev in pt-BR, ≤8 lines. STOP for "aprovado".
```

---

## 3. Toolkit fora do repositório, com memória por projeto

### 3.1 Onde fica cada coisa

Nada é criado nem alterado no repositório do projeto, nem no `.gitignore`. Tudo fica no perfil do usuário (Windows: `C:\Users\<usuário>\`).

```
~/.claude/                          # escopo de usuário do Claude Code (vale para qualquer repo)
  CLAUDE.md                         # 3–5 linhas, inglês: "Reply to developer in pt-BR." + ponteiro para /dev
  settings.json                     # permissões + hooks (caminhos absolutos)
  skills/dev/
    SKILL.md                        # roteador; descrição curta
    steps/refine.md requirements.md prototype.md plan.md exec.md test.md review.md pr.md
    routes.md                       # tabela de rotas
  agents/
    explorer.md                     # Haiku, só leitura, devolve arquivo:linha
    reviewer.md                     # Sonnet/Opus, só leitura, recebe o diff
  hooks/
    session-start.ps1               # injeta o perfil do projeto atual (se existir)
    guard.ps1                       # bloqueia ações perigosas
    devkit.ps1                      # funções determinísticas: id do projeto, staleness, medição

~/.devkit/projects/<project-id>/    # MEMÓRIA POR PROJETO
  profile.md                        # stack, comandos, padrões, proibições, bancos dev x prod (sem segredos)
  map.md                            # área → arquivos-chave, com base_commit
  decisions.md                      # decisões aprovadas (curto, só acrescenta)
  lessons.md                        # correções suas ("não use X", "o padrão aqui é Y")
  tasks/<slug>/                     # = $TASK
    state.md idea.md spec.md plan.md test-plan.md test-report.md review.md prototype/
```

**Por que uma skill só (`dev`) com arquivos de etapa, em vez de 8 skills:** o Claude Code mantém a *descrição* de cada skill no contexto o tempo todo, e o corpo só é carregado quando a skill é usada. Com uma skill, uma descrição só fica permanente; cada `steps/*.md` é lido somente quando aquela etapa roda.

**Distribuição:** o toolkit fica num repositório git **próprio**, separado dos projetos. Um script `install.ps1` copia ou cria links para `~/.claude/`. Atualizar é `git pull` + `install.ps1`.

### 3.2 Identificação do projeto

- `project-id` = hash curto da URL normalizada do `git remote origin`. Assim, dois clones do mesmo repositório compartilham a memória.
- Sem remote: hash do caminho da raiz do repositório.
- Calculado por script (`devkit.ps1`), sem gastar tokens do LLM.

### 3.3 Como a memória evita reler o projeto

| Arquivo | Quando é lido | Tamanho alvo | Quando muda |
|---|---|---|---|
| `profile.md` | Toda sessão (hook `SessionStart`), entra no prefixo em cache | ≤ ~1.500 tokens | Raramente: só quando você aprova uma mudança |
| `map.md` | Só pelas etapas que precisam, e **só a seção da área afetada** (busca, não leitura inteira) | Livre, por seções | Quando a área muda (ver abaixo) |
| `decisions.md`, `lessons.md` | Pelo roteador e pela etapa de plano | Curtos | No fim de cada demanda |
| `tasks/<slug>/*` | Só pela etapa seguinte | Curtos | A cada etapa |

**Atualização incremental (sem LLM quando nada mudou):**
1. `map.md` guarda o `base_commit` de quando foi gerado.
2. No `/dev`, o script roda `git diff --name-only <base_commit>..HEAD`.
3. Nenhum arquivo mapeado mudou → usa o mapa como está (custo zero).
4. Algum mudou → o explorador (Haiku) reexplora **só aquelas áreas**, atualiza as seções e o `base_commit`.
5. Primeira vez no projeto → `/dev init`: o explorador gera `profile.md` e `map.md`, e você revisa o `profile.md` (em pt-BR no chat; arquivo em inglês).

**Aprendizado:** quando você corrige o agente, a regra vai para `lessons.md`, com a sua confirmação. Na próxima demanda ele não repete o erro e não precisa redescobrir a regra.

**Relação com a memória automática do Claude Code:** ela também fica fora do repositório, mas é organizada pelo caminho da pasta (outro clone = outra memória) e em texto livre. A memória do toolkit é estruturada e tem a atualização incremental acima. As duas podem conviver; a do toolkit é a fonte para o fluxo `/dev`.

### 3.4 Roteador adaptativo

`/dev <demanda>` (MODE: PLAN):
1. O script calcula o `project-id` e se o mapa está desatualizado. Sem perfil → sugere `/dev init`.
2. Busca no `map.md` as áreas da demanda. Se faltar algo, o explorador procura (≤15 refs arquivo:linha).
3. Classifica: tipo (bug, feature, refatoração, visual, infra), tamanho (P/M/G), se toca banco, se toca área sensível e se tem UI nova. Se não conseguir, faz até 3 perguntas.
4. Monta a rota a partir de `routes.md`:

| Demanda | Rota |
|---|---|
| Bug P, sem banco | reproduzir → plano curto em `state.md` → 5 + teste de regressão → 7a leve → 8 |
| Bug M/G ou causa incerta | 1 (diagnóstico) → 4 → 5 → 6 (fluxos afetados) → 7 → 8 |
| Feature P sem UI nova | 2 enxuto → 4 → 5 → 6 → 7 → 8 |
| Feature com UI nova | 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 |
| Refatoração | 4 ("comportamento não muda") → 5 → testes existentes → 7 → 8 |
| Ajuste visual | 3 opcional → 5 → 6 visual (desktop + celular) → 8 |

Regras que valem em qualquer rota: toca banco → migrations idempotentes com rollback e revisão das migrations; área sensível → `/security-review` obrigatório; tamanho G → aprovação depois de 2 e de 4.

5. Grava `state.md` (inglês, `chave: valor`):
```
slug: export-report-csv
route: 2>4>5>6>7>8
flags: db
step: 4
approved: spec=2026-12-13 plan=pending
next: plan
```
6. Mostra a rota em pt-BR em até 5 linhas e para. `/dev continuar` lê só o `state.md` e segue de onde parou, em qualquer sessão.

### 3.5 Qualidade e segurança

- **Aprovações registradas:** cada etapa confere em `state.md` se a anterior foi aprovada antes de começar.
- **Hook `guard.ps1` (`PreToolUse`)** bloqueia de fato: rodar migrations, `git push --force`, conexão com o banco marcado como produção no `profile.md`, `git commit` sem `review.md` aprovado, e escrita em arquivos do projeto durante MODE: PLAN.
- **Hook `PostToolUse`:** lint e format só no arquivo editado, mostrando só os erros.
- **Permissões** em `~/.claude/settings.json`: libera comandos de leitura e teste e nega os perigosos.
- **Teste de carga:** só em banco local/dev, com dados marcados, confirmação explícita e verificação de limpeza.
- **Antes do PR:** build, lint, testes, revisão sem bloqueantes e migrations revisadas. Faltando um, não abre.
- **Reaproveitar o que já existe:** Plan mode, `/code-review`, `/security-review` e `/simplify`.
- **Sem segredos na memória:** `profile.md` guarda nomes de ambiente e de variáveis, nunca senhas nem strings de conexão.

### 3.6 Modelo por etapa

| Etapa | Modelo |
|---|---|
| Explorar, mapear, rodar testes | Haiku |
| Requisitos, implementar, corrigir | Sonnet |
| Plano e revisão quando há banco, área sensível ou tamanho G | Opus |

---

## 4. Como validar antes de adotar

1. Montar o toolkit e rodar `/dev init` num projeto real.
2. Escolher 3 demandas de referência (bug P, feature P e feature com UI).
3. Para cada técnica da seção 2.2, medir tokens com e sem ela (`count_tokens` para os textos fixos; `/cost` para a demanda inteira) e comparar o resultado.
4. Manter só o que economiza sem piorar o resultado; ajustar `routes.md` pelo que for observado.

Observação: o `count_tokens` exige uma credencial da API da Anthropic (`ant auth login` ou `ANTHROPIC_API_KEY`), separada da assinatura do Claude.
