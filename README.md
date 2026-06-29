# scaffold-harness

> Gere um **harness de agentes completo** — orquestrador, especialistas de domínio com
> escopo fechado, reviewer read-only, hooks/plugins de escopo/guard/stop, rules, skills e
> commands — para o **seu projeto**, derivado dele mesmo, para **Claude Code** e/ou
> **OpenCode**.

`scaffold-harness` é uma **skill** instalável. Ao rodar dentro de um projeto, ela:

1. **Descobre** o projeto (CLAUDE.md / AGENTS.md / SPEC / PLAN / código, scripts de
   build/test/lint, layout de pastas, domínios reais);
2. **Apresenta um plano** dos agents/rules/commands que vai criar e pede seu OK;
3. **Materializa** um harness operacional de subagentes — com **escopo imposto por
   hooks (Claude Code) ou plugins TypeScript (OpenCode)**, não só por texto no prompt.

A regra de ouro: **deriva, não copia.** Nenhum nome de domínio, glob, comando ou regra é
hardcoded — tudo tem origem rastreável no seu repositório.

---

## Por que isso existe

Configurar subagentes "de verdade" (com escopo fechado, gates de verificação e um reviewer
que não consegue escrever no repo) é repetitivo e fácil de errar. Esta skill encapsula uma
arquitetura testada e a **regenera para cada projeto**, em vez de você copiar e adaptar um
`.claude/` de outro lugar (e arrastar resíduos que não pertencem ao seu projeto).

### A arquitetura gerada (a "forma")

```
<harness>/
├── agents/
│   ├── <orquestrador>     # primário; coordena e delega, não edita código de produto
│   ├── <dominio-1>        # especialista de escopo fechado (só mexe nas suas pastas)
│   ├── <dominio-2>
│   ├── ...                # um agent por domínio REAL detectado no seu projeto
│   └── <reviewer>         # read-only; último a ser chamado, audita o diff
├── hooks/ (Claude Code)  |  plugin/ (OpenCode, TypeScript)
│   ├── pre-edit-scope     # bloqueia edits fora do escopo do domínio
│   ├── pre-bash-guard     # bloqueia comandos fora do papel (push/deploy/publish)
│   ├── post-edit-test     # roda o teste escopado após editar
│   ├── stop-gate          # impede concluir com test/build vermelho
│   └── reviewer-readonly  # nega QUALQUER mutação do repo
├── rules/                 # constraints invioláveis + convenções + gotchas por domínio
├── skills/                # procedimentos guiados só onde o projeto justifica
└── commands/              # /implementar, /revisar, /diagnosticar, /corrigir, /entregar
```

| Conceito | Claude Code | OpenCode |
|---|---|---|
| Agents | `.claude/agents/*.md` (frontmatter YAML) | `.opencode/agent/*.md` + `opencode.json` |
| Escopo / guard / stop | hooks shell `.sh` (PreToolUse/PostToolUse/Stop) | **plugins TypeScript** (`tool.execute.before/after`) |
| Reviewer read-only | hook `pre-tool-use.sh` bloqueia mutação | plugin TS nega edit/write/bash mutável |
| Rules | `.claude/rules/*.md` | `.opencode/rules/*.md` citadas no prompt do agent |
| Commands | `.claude/commands/*.md` | `.opencode/command/*.md` |
| Skills | `.claude/skills/<n>/SKILL.md` | `.opencode/skill/<n>/SKILL.md` |

---

## Instalação

### Claude Code (via plugin marketplace)

```bash
# 1. Adicione este repositório como marketplace
/plugin marketplace add bittencourtthulio/scaffold-harness

# 2. Instale o plugin
/plugin install scaffold-harness
```

Pronto — a skill `scaffolding-agent-harness` fica disponível em qualquer projeto. Para
usar, abra o projeto-alvo e peça:

```
gere o harness de agentes deste projeto
```

> Também funciona via cópia manual: copie `skills/scaffolding-agent-harness/` para
> `.claude/skills/` do seu projeto (ou para `~/.claude/skills/` para uso global).

### OpenCode (via instalador ou cópia)

```bash
# A partir da raiz do projeto-alvo:
curl -fsSL https://raw.githubusercontent.com/bittencourtthulio/scaffold-harness/main/install-opencode.sh | bash
```

Isso copia a skill para `.opencode/skill/scaffolding-agent-harness/` do projeto. Depois,
no OpenCode, peça: *"gere o harness de agentes deste projeto"*.

> Cópia manual: clone este repo e copie `skills/scaffolding-agent-harness/` para
> `.opencode/skill/` do seu projeto.

---

## Como usar

1. **Abra um projeto** que tenha pelo menos um artefato de especificação — idealmente um
   `CLAUDE.md` / `AGENTS.md` / `SPEC.md` / `PLAN.md`, mas a skill também inspeciona o
   código e os scripts do `package.json`.
2. **Invoque a skill** (peça para gerar o harness). Você pode passar dicas:
   - `"foque em backend"`
   - `"use opus no reviewer"`
   - `"não crie skills"`
   - `"só Claude Code"` / `"só OpenCode"` / `"ambos os runtimes"`
3. **Revise o plano** que a skill apresenta ao fim da descoberta (domínios, agents, rules,
   commands, runtime alvo) e dê OK.
4. A skill **materializa** o harness e entrega um relatório com a árvore gerada por
   runtime, o que cada agent cobre e os comandos de verificação ligados aos gates.

### Exemplo de fluxo

```
você  → "gere o harness de agentes deste projeto, ambos os runtimes"
skill → [lê CLAUDE.md, package.json, mapeia pastas]
skill → "Detectei 3 domínios: data (src/db, prisma), api (src/routes, src/services),
         ui (src/components, src/pages). Comando de verificação: `pnpm test`.
         Vou criar: orquestrador + 3 especialistas + reviewer; rules de constraints e
         convenções; commands implementar/revisar/corrigir/entregar; alvos: .claude/ e
         .opencode/. OK?"
você  → "ok"
skill → [cria .claude/ e .opencode/, valida os hooks/plugins, relata a árvore]
```

---

## O que fica garantido no harness gerado

- **Escopo fechado de verdade.** Cada especialista só edita as pastas do seu domínio — um
  hook/plugin bloqueia o resto.
- **Reviewer read-only de verdade.** Não confia no prompt: o hook/plugin nega edit/write e
  qualquer bash que mute o repositório.
- **Gates de saída com verde real.** O agente não conclui com test/build vermelho.
- **Orquestrador que delega.** Nunca pede para *você* rodar comandos; planeja, delega,
  revisa e entrega com a saída real colada.
- **Contratação de novos domínios.** Se um pedido futuro cair fora dos domínios cobertos,
  o orquestrador cria o agent + hooks/plugins + rule novos no mesmo padrão.
- **Métricas de qualidade nos commands de review e entrega.** Ambos medem, reportam (com
  saída real) e **bloqueiam acima dos limiares**:
  - **Complexidade ciclomática** — caminhos independentes (`if/else/for/while`) por função.
  - **Índice de manutenibilidade** (0–100) — LOC + complexidade + volume de Halstead.
  - **Duplicação de código** (%) — linhas copiadas/coladas.
  - **Cobertura de código** (do diff) — % de linhas/branches novas exercitadas pela suíte.
  - **Pirâmide de testes** — distribuição certa de unit/integração/E2E para o que mudou.
  - **Segurança & dependências** — audit de deps (CVE), SAST e secret scan no diff.

  A ferramenta é detectada da stack do projeto (`eslint`/`radon`/`gocyclo`/`pmd`/`jscpd`,
  `vitest`/`coverage`/`diff-cover`, `osv-scanner`/`semgrep`/`gitleaks`/`npm audit`…) e os
  limiares saem do projeto (ou usam os padrões). Detalhes em
  [`code-metrics.md`](skills/scaffolding-agent-harness/references/code-metrics.md) e
  [`test-and-quality-gates.md`](skills/scaffolding-agent-harness/references/test-and-quality-gates.md).

---

## Estrutura deste repositório

```
scaffold-harness/
├── README.md
├── LICENSE
├── install-opencode.sh                       # instalador para projetos OpenCode
├── .claude-plugin/
│   ├── plugin.json                           # manifesto do plugin Claude Code
│   └── marketplace.json                      # marketplace de 1 plugin
├── skills/
│   └── scaffolding-agent-harness/
│       ├── SKILL.md                          # a skill: fases 0–6, cross-runtime
│       └── references/
│           ├── architecture.md               # a "forma" comum
│           ├── claude-code-target.md         # materialização em .claude/
│           ├── opencode-target.md            # materialização em .opencode/ (plugins TS)
│           ├── code-metrics.md               # complexidade/manutenibilidade/duplicação + limiares + tooling
│           ├── test-and-quality-gates.md     # cobertura/pirâmide de testes/segurança & deps + limiares + tooling
│           └── origem-scaffold-claude.md     # comando original que originou a skill
└── examples/
    └── README.md
```

---

## Princípios

- **Derive, não copie** — zero resíduo de outro projeto.
- **Escopo fechado por agent** — imposto por hook/plugin, não só por texto.
- **Reviewer read-only de verdade.**
- **Gates exigem verde real.**
- **Mínimo de ferramentas e arquivos** — menos, porém certo.
- **Idempotência** — se já existe um harness, estende/atualiza preservando customizações.

---

## Licença

[MIT](LICENSE) © Thulio Bittencourt
