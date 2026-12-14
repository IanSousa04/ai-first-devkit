## devkit: ajuda rápida

**Comandos**
- `/dev init`: cria ou atualiza a memória do projeto (rode uma vez por projeto)
- `/dev <demanda>`: começa uma demanda, ex.: `/dev adicionar filtro por data no relatório`
- `/dev continuar`: retoma a demanda ativa, inclusive em outra sessão
- `/dev status`: mostra a demanda ativa e a próxima etapa
- `/dev help`: esta ajuda

**Como uma demanda anda**
1. O devkit classifica a demanda e mostra a rota de etapas (um bug pequeno tem menos etapas que uma feature com tela nova).
2. As etapas de **planejamento** só leem o código e escrevem documentos. As de **execução** alteram o código.
3. Nas etapas com aprovação, responda exatamente `aprovado` para seguir, ou envie ajustes em texto livre.
4. No fim, ele propõe a branch, o commit e o texto do PR, e só publica depois do seu `aprovado`.

**Onde ficam os arquivos**
- Documentos da demanda (ideia, requisitos, plano, testes, revisão, protótipo): `_devkit-temp/<demanda>/` no seu repositório. É temporária e nunca é commitada (um hook local bloqueia).
- Memória do projeto (perfil, mapa, lições): `~/.devkit/projects/`, fora do repositório.

**O agente nunca faz sem você**
- rodar migrations;
- commit antes da revisão aprovada;
- push ou PR antes do seu `aprovado`;
- push --force;
- comandos que citem os marcadores de produção do perfil.

**Dicas**
- Se ele errar uma convenção do projeto, corrija: no fim da demanda, a correção vira lição e ele não repete.
- Antes de cada demanda nova, o devkit avisa se há atualização e pergunta se você quer instalar.
