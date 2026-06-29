---
description: Gera um harness .claude/ completo (orquestrador + agents de domínio + reviewer, hooks de escopo/guard/stop, rules incondicionais e de domínio, skills e commands) para o PROJETO ATUAL, derivando tudo do CLAUDE.md / SPEC / PLAN encontrados. Sem nenhum conteúdo fixo — descobre domínios, escopos e comandos a partir do projeto onde roda.
---

# /scaffold-claude — Gerar harness `.claude/` específico do projeto atual

Você vai **construir, do zero, um harness de agentes em `.claude/`** para o projeto
em que este comando está rodando. A arquitetura (a "forma") é fixa e descrita
abaixo; **todo o conteúdo** (quais domínios existem, que pastas cada agente
controla, quais comandos rodam build/test/lint, quais são as regras invioláveis)
é **descoberto a partir deste projeto** — nunca copiado de outro.

> ⚠️ **Regra de ouro deste gerador:** nada de hardcode de um projeto específico.
> Se você se pegar escrevendo "NFe", "SEFAZ", "multi-tenant", "Prisma", "Vercel"
> sem ter encontrado isso nos artefatos DESTE projeto, pare — você está copiando,
> não derivando. Cada domínio, escopo, comando e regra precisa ter origem
> rastreável no CLAUDE.md / SPEC / PLAN / código deste repositório.

`$ARGUMENTS` pode conter dicas do usuário (ex.: "foque em backend", "use opus no
reviewer", "não crie skills"). Respeite-as.

---

## Fase 0 — Descoberta (read-only, obrigatória antes de escrever)

Não escreva nenhum arquivo ainda. Primeiro entenda o projeto:

1. **Leia os artefatos de especificação**, na ordem em que existirem:
   - `CLAUDE.md` (raiz e quaisquer aninhados), `AGENTS.md`, `GEMINI.md`
   - `SPEC.md` / `spec.md`, `PLAN.md` / `plan.md`, `README.md`
   - `.cursor/rules`, `docs/` relevantes
2. **Inspecione a estrutura real** com Glob/Grep/Bash:
   - layout de pastas de topo (monorepo? app único? packages?)
   - `package.json` (workspaces, scripts: o que é `build`/`test`/`lint`/`typecheck`?)
   - linguagem(ns), framework(s), gerenciador de pacotes (`npm`/`pnpm`/`yarn`/`bun`/outro), runner de testes
   - se já existe `.claude/` — leia o que houver e **estenda/atualize** em vez de duplicar
3. **Detecte o ambiente de hook** disponível:
   - há `python3`? `jq`? (os hooks parseiam o JSON do stdin; prefira `jq` se existir,
     senão `python3`, senão um fallback `grep`/`sed` — escolha UM e use consistente)
   - shell padrão (`bash`/`zsh`); os scripts usam `#!/usr/bin/env bash`
4. **Derive o mapa de domínios.** A partir do que leu, liste os domínios reais
   deste projeto e, para cada um: as **pastas/globs** que ele controla, sua
   **responsabilidade**, e os **comandos de verificação** que se aplicam a ele.
   Os domínios saem do projeto — exemplos do *tipo* de eixo (NÃO use estes nomes
   se não couberem): camada de dados, camada de API/serviço, UI/frontend, lógica
   de domínio/núcleo, infra/build/config, testes/qualidade. Use **os nomes e
   fronteiras reais** deste repositório.
5. **Derive as regras invioláveis.** Procure por seções tipo "Nunca fazer",
   "Constraints", "Segurança", invariantes de arquitetura, fronteiras de pacote,
   contratos de API, convenções de nomenclatura/tipagem. Essas viram as `rules/`.

**Ao final da Fase 0, apresente ao usuário um plano curto** (em texto, não em
arquivo): a lista de agents que vai criar com o escopo de cada um, as rules, as
skills e os commands, e o comando de verificação principal detectado. **Peça OK.**
Só prossiga para a Fase 1 após confirmação (a menos que `$ARGUMENTS` já autorize
explicitamente seguir sem perguntar).

---

## Arquitetura a reproduzir (a "forma")

Independente do projeto, o harness sempre tem esta topologia:

```
.claude/
├── agents/
│   ├── <orquestrador>.md         # primário; coordena, não escreve código de produto
│   ├── <dominio-1>.md            # especialista de escopo fechado + hooks
│   ├── <dominio-2>.md
│   ├── ...                       # um por domínio real descoberto
│   └── <reviewer>.md             # read-only; último a ser chamado
├── hooks/
│   ├── <dominio-1>/
│   │   ├── pre-edit-scope.sh     # bloqueia Edit/Write fora das pastas do domínio
│   │   ├── pre-bash-guard.sh     # bloqueia comandos fora do papel do agente
│   │   ├── post-edit-test.sh     # (se há testes) roda o teste do escopo após editar
│   │   └── stop-<gate>.sh        # gate de saída: test/build/validate verde
│   ├── <dominio-2>/...
│   └── <reviewer>/
│       └── pre-tool-use.sh       # impede QUALQUER mutação do repo (read-only)
├── rules/
│   ├── <incondicional-1>.md      # ex.: a regra de segurança/constraints do projeto
│   ├── <convencoes>.md           # convenções gerais que atravessam domínios
│   └── <dominio>/<regra>.md      # gotchas por domínio (um subdir por domínio)
├── skills/
│   └── <skill>/SKILL.md          # skills acionáveis por contexto (ver Fase 4)
└── commands/
    └── <comando>.md              # despacham o orquestrador (ver Fase 5)
```

Adapte a **quantidade** (quantos domínios) e os **nomes** ao projeto. Um projeto
pequeno pode ter 2 domínios; um monorepo grande, 6+. Não invente domínios que o
projeto não tem; não funda dois domínios reais em um só.

Use a língua predominante dos artefatos do projeto (CLAUDE.md/SPEC) para os textos
gerados — se o projeto está em português, gere em português; se em inglês, inglês.

---

## Fase 1 — Agents

Para cada domínio descoberto, crie `.claude/agents/<nome>.md`:

**Frontmatter** (YAML):
- `name`: kebab-case, o nome do domínio.
- `description`: quando o agente deve ser usado — cite as **pastas/globs reais** e,
  se o projeto tiver um PLAN com tasks, as tasks que ele cobre. Escreva no estilo
  "Use para … Use proativamente ao tocar `<glob>`."
- `tools`: mínimo necessário. Especialistas que escrevem: `Read, Edit, Write,
  Grep, Glob, Bash`. Orquestrador: `Read, Bash, Agent, TodoWrite` (ele coordena,
  não edita código). Reviewer: `Read, Grep, Glob, Bash` (sem Edit/Write).
- `model`: escolha por custo/risco. Trabalho de raciocínio pesado/arriscado →
  modelo mais forte; coordenação/review → intermediário. Se não tiver base para
  decidir, omita (herda o da sessão) ou use o que `$ARGUMENTS` pedir.
- `hooks`: declare inline os hooks do agente apontando para
  `$CLAUDE_PROJECT_DIR/.claude/hooks/<dominio>/<arquivo>.sh`, com os matchers
  certos (`Bash`, `Edit|Write`, `Stop`). Espelhe exatamente os arquivos que você
  vai criar na Fase 2.

**Corpo** (markdown): papel do agente, skills que ele deve carregar antes de
começar (se houver), responsabilidades, os padrões DESTE projeto que ele precisa
respeitar (extraídos do CLAUDE.md/rules), uma seção **"NUNCA faça"** com as
violações do domínio, e uma seção **"Verificação antes de concluir"** dizendo qual
comando real rodar e exigindo evidência (saída real) antes de afirmar que passa.

### O orquestrador (sempre crie um)
Agente primário, é com quem o usuário fala. Frontmatter com `tools: Read, Bash,
Agent, TodoWrite`. Corpo contém:
- um **"Mapa de agentes especializados"** (tabela domínio → quando chamar),
  preenchido com os agents que você criou;
- o **fluxo de trabalho**: clarificação → plano (decompor em fases/tasks com agente
  responsável e dependências; paralelo para independentes, sequência para
  dependentes; usar `TodoWrite`) → execução via `Agent` → **revisão pelo reviewer**
  → entrega com resumo e saída real de testes/build;
- **"Contratação de novos agentes"**: se um pedido cai num domínio não coberto, ele
  avisa o usuário, pede OK, e cria o agent + hooks + rule novos seguindo este mesmo
  padrão;
- a regra de ouro: **nunca peça ao usuário para rodar comandos** — toda ação
  executável por ferramenta é delegada e executada;
- lembrete de invocar a skill de segurança/guarda (se o projeto tiver uma) antes de
  delegar tarefas sensíveis.

### O reviewer (sempre crie um)
Read-only, **último** chamado em toda tarefa que gera código. `tools: Read, Grep,
Glob, Bash` (sem Edit/Write). Corpo:
- papel: audita o diff contra as rules incondicionais, o CLAUDE.md e as rules de
  domínio; pode rodar build/lint/test/typecheck mas **nada que mude o repo**;
- um **checklist** organizado por tema (segurança/constraints, arquitetura/
  fronteiras, convenções, testes) preenchido com as regras reais do projeto;
- **formato de saída** por achado: `[SEVERIDADE] título / File: caminho:linha /
  Rule: qual regra / Detail / Fix`, severidades **BLOQUEANTE / IMPORTANTE /
  SUGESTÃO**, terminando com um Summary (contagem, saída real dos comandos,
  veredito de merge);
- "evidência antes de afirmar": cole a saída real, nunca declare verde sem ver.

---

## Fase 2 — Hooks

Para **cada agent de domínio**, crie os scripts em `.claude/hooks/<dominio>/`.
Todos: `#!/usr/bin/env bash`, comentário-cabeçalho explicando o que faz, parse do
JSON do stdin pelo método detectado na Fase 0 (`jq`/`python3`/fallback),
`exit 2` para **bloquear** (com mensagem clara no `stderr` explicando o porquê e
para qual agente redirecionar), `exit 0` para permitir.

- **`pre-edit-scope.sh`** — PreToolUse(Edit|Write). Extrai `tool_input.file_path`;
  se vazio, `exit 0`. Se o path casa com os **globs do domínio**, `exit 0`; senão
  `exit 2` com mensagem dizendo qual agente cuida daquele path.
- **`pre-bash-guard.sh`** — PreToolUse(Bash). Extrai `tool_input.command`. Bloqueia
  comandos **fora do papel** do agente: tipicamente `git push`/deploy/publish para
  todos os especialistas; mais o que for incoerente com o domínio (ex.: acesso a
  banco num agente de lógica pura; chamadas de rede a serviços externos que os
  testes deveriam mockar). Derive os padrões do projeto — não copie regras de um
  domínio que aqui não existe.
- **`post-edit-test.sh`** — PostToolUse(Edit|Write), **só se o projeto tem testes**.
  Roda o comando de teste **escopado** ao domínio (ex.: o pacote/área alterada).
  Use `set -uo pipefail` (não `-e`, para você controlar o relato). Mostre falha de
  forma útil; não precisa `exit 2` aqui se preferir só alertar — escolha conforme o
  rigor que o projeto pede (o gate forte fica no Stop).
- **`stop-<gate>.sh`** — Stop. Gate de encerramento: roda o verificador real do
  domínio (`test` verde, ou `build` verde, ou `validate` do schema, conforme o
  domínio) e dá `exit 2` se falhar, impedindo o agente de concluir com vermelho.
  Escolha o gate certo por domínio (um domínio de schema valida o schema; um de
  build roda build; um de código com testes roda os testes).

Para o **reviewer**, crie `.claude/hooks/<reviewer>/pre-tool-use.sh` — PreToolUse
(sem matcher, pega tudo): bloqueia `Edit|Write|MultiEdit|NotebookEdit` e qualquer
comando Bash que **mute** o repositório (git que escreve, `rm/mv/cp/mkdir/chmod`,
instalação de deps, `>`/`>>`/`tee`/`sed -i`, migrate/db push). Permite só inspeção
read-only e os runners de verificação.

`chmod +x` em todos os `.sh` criados (via Bash).

Garanta que os caminhos dos hooks no frontmatter de cada agent batem exatamente
com os arquivos criados aqui.

---

## Fase 3 — Rules

Crie `.claude/rules/`:

- **Rules incondicionais** na raiz de `rules/`: uma para as **constraints/segurança
  invioláveis** do projeto (a seção "Nunca fazer"/"Constraints" vira aqui, cada
  regra com o *porquê* — o que quebra se violar), e uma de **convenções gerais**
  (tipagem, nomenclatura, formato de resposta/erro, fonte de verdade de tipos,
  fronteiras de pacote, política de testes). Se o projeto não tem constraints de
  segurança, não invente uma — crie só as que existem.
- **Rules de domínio** em `rules/<dominio>/<regra>.md`: os **gotchas** de cada
  domínio que não se inferem lendo um arquivo isolado (armadilhas de framework,
  ordem obrigatória de operações, contratos fixos, escopo fechado do agente).
- Cada rule: título curto, bullets densos e específicos, e **links `[[nome]]`**
  para rules relacionadas (use o `name`/slug da outra rule). Sem encher linguiça —
  só o que não é óbvio do código.

---

## Fase 4 — Skills

Crie skills em `.claude/skills/<nome>/SKILL.md` **para operações recorrentes e
arriscadas DESTE projeto** — aquelas em que vale ter um procedimento guiado. Boas
candidatas, se aplicáveis: criar um artefato repetitivo no padrão da casa (uma
rota, uma tela, um módulo), um "guarda" que audita as regras invioláveis antes de
finalizar, um fluxo de domínio com ordem/contratos rígidos. **Não crie skills
genéricas** que não agregam sobre o conhecimento base — só as que codificam um
padrão real e repetido do projeto.

Cada `SKILL.md`: frontmatter com `name` (kebab-case) e `description` (gatilhos
concretos: "Use ao …", "Dispara quando o usuário pede …"); corpo com "Quando usar"
/ "Quando NÃO usar", o procedimento passo a passo, red flags ✅/🚩, exemplo de
input→output, e um checklist final. Se uma skill precisar de material de apoio,
use `references/` dentro da pasta da skill.

Se `$ARGUMENTS` pedir para pular skills, pule esta fase.

---

## Fase 5 — Commands

Crie `.claude/commands/<nome>.md` que **despacham o orquestrador** para os fluxos
recorrentes do projeto. Núcleo recomendado (adapte nomes/idioma ao projeto):
- um comando de **implementação ponta-a-ponta** (clarificação → plano → execução
  TDD → verificação → review);
- um comando de **review** read-only do diff (despacha só o reviewer);
- comandos de **diagnóstico de bug** e **correção de bug** (diagnóstico é
  read-only; correção corrige na causa-raiz com TDD e fecha com reviewer);
- um comando de **deploy/entrega** que roda os verificadores reais (`test`/`build`/
  `lint`/`typecheck` detectados) antes de qualquer publicação, e só faz git/deploy
  **sob pedido explícito** (respeite os hooks/guardas).

Cada command: frontmatter com `description`; corpo explicando as fases, o **Uso**
(`/<comando> <args>`), e quais agentes/refs envolve. Não liste passos manuais para
o usuário rodar — tudo é executado via ferramenta pelos agentes.

---

## Fase 6 — Fechamento

1. **Valide os hooks**: confira que cada `.sh` é executável, tem shebang, parseia o
   stdin pelo método detectado, e que os caminhos no frontmatter dos agents
   existem de fato. Faça um teste rápido de um hook de scope passando um JSON de
   exemplo no stdin (ex.: um path dentro e um fora do escopo) e confirme `exit 0`
   vs `exit 2`.
2. **Não rode** build/test/deploy do projeto inteiro como parte do scaffold (a
   menos que o usuário peça) — você só criou a infra de agentes, não mudou código
   de produto.
3. **Relate** ao usuário: a árvore de `.claude/` gerada, o que cada agent cobre,
   quais comandos de verificação foram detectados e ligados aos hooks, e o que
   ficou como decisão em aberto (ex.: escolha de model, skills que faria sentido
   adicionar depois). Aponte como contratar um novo domínio depois (o orquestrador
   já sabe fazer isso).

---

## Princípios (não viole)

- **Derive, não copie.** Todo nome de domínio, glob, comando e regra tem origem
  rastreável neste projeto. Zero resíduo de outro projeto.
- **Escopo fechado por agent.** Cada especialista só mexe nas suas pastas; os hooks
  de scope/guard são o que torna isso real, não só texto no prompt.
- **Reviewer é read-only de verdade** — o hook impede mutação, não confie só no
  prompt.
- **Gates de saída exigem verde real** — o agente não encerra com test/build
  vermelho.
- **Mínimo de ferramentas e de arquivos.** Não crie um domínio, skill ou command
  que o projeto não justifica. Menos, porém certo.
- **Idempotência.** Se já existe `.claude/`, estenda/atualize com cuidado em vez de
  sobrescrever cegamente; preserve customizações do usuário.
