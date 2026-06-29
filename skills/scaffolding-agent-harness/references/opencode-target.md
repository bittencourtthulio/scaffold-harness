# Alvo: OpenCode (`.opencode/` + `opencode.json`)

Como materializar a "forma" (ver `architecture.md`) no runtime do OpenCode. O OpenCode
não tem hooks shell; o escopo/guard/stop é imposto por **plugins TypeScript** que
interceptam a execução de ferramentas.

```
projeto/
├── opencode.json                    # registra agents, permissions e plugins
└── .opencode/
    ├── agent/<nome>.md              # agents (markdown + frontmatter)
    ├── plugin/<dominio>-scope.ts    # plugins de escopo/guard/stop
    ├── plugin/reviewer-readonly.ts
    ├── rules/<regra>.md             # rules (citadas nos prompts dos agents)
    ├── command/<comando>.md         # commands
    └── skill/<skill>/SKILL.md       # skills
```

> Antes de gerar, confirme a versão do OpenCode do usuário (`opencode --version`). A API
> de plugin é estável em torno de `tool.execute.before` / `tool.execute.after`, mas nomes
> exatos de campos podem variar; ajuste ao que a versão instalada expõe.

## opencode.json

Registra os agents e (onde der) as permissions. Exemplo:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "agent": {
    "orchestrator": {
      "mode": "primary",
      "description": "Orquestrador: coordena, planeja e delega. Não edita código de produto.",
      "tools": { "write": false, "edit": false }
    },
    "data-layer": {
      "mode": "subagent",
      "description": "Especialista em src/db/**, prisma/**. Use ao tocar persistência.",
      "tools": { "write": true, "edit": true, "bash": true }
    },
    "reviewer": {
      "mode": "subagent",
      "description": "Reviewer read-only. Audita o diff. Nunca edita.",
      "tools": { "write": false, "edit": false }
    }
  },
  "permission": {
    "bash": {
      "git push": "deny",
      "npm publish": "deny",
      "*deploy*": "deny"
    }
  }
}
```

`mode: primary` é o agent com quem o usuário fala (orquestrador). `mode: subagent` são os
especialistas e o reviewer. O bloco `tools` desliga write/edit onde o papel não permite —
**primeira linha de defesa**, complementada pelos plugins (escopo por glob, que o config
sozinho não expressa).

## Agents — `.opencode/agent/<nome>.md`

Mesmo conteúdo conceitual do alvo Claude Code, frontmatter no estilo OpenCode:

```yaml
---
description: >
  Use para mudanças em modelos, migrations e acesso a dados (src/db/**, prisma/**).
mode: subagent
tools:
  write: true
  edit: true
  bash: true
---

# Agente: data-layer

Papel, responsabilidades, padrões do projeto (extraídos do CLAUDE.md/AGENTS.md).

## Rules que você DEVE seguir
- @.opencode/rules/constraints.md
- @.opencode/rules/data-layer.md

## NUNCA faça
- ...

## Verificação antes de concluir
Rode `npm test -- src/db` e cole a saída real antes de afirmar que passou.
```

Como o OpenCode não carrega `rules/` condicionalmente como o Claude Code, **cite as rules
explicitamente** no corpo de cada agent (via `@caminho` ou listando os bullets-chave).

## Plugins — `.opencode/plugin/*.ts`

Um plugin exporta uma função que recebe o contexto e devolve handlers de eventos. Os dois
hooks centrais:
- `tool.execute.before(input, output)` — roda **antes** da ferramenta; lance um erro para
  **bloquear**.
- `tool.execute.after(input, output)` — roda **depois**; use para o gate pós-edição.

### Escopo + guard de um domínio — `data-layer-scope.ts`

```ts
import type { Plugin } from "@opencode-ai/plugin"

// Impõe o escopo do agente data-layer: só edita src/db/** e prisma/**,
// e bloqueia comandos fora do papel (push/deploy/publish).
const SCOPE = [/^src\/db\//, /^prisma\//]
const FORBIDDEN_BASH = [/git\s+push/, /npm\s+publish/, /deploy/, /vercel\s/]

export const DataLayerScope: Plugin = async ({ project, client, $ }) => {
  return {
    "tool.execute.before": async (input, output) => {
      // input.agent identifica o agente ativo; só aplica ao data-layer.
      if (input.agent !== "data-layer") return

      if (input.tool === "edit" || input.tool === "write") {
        const path: string = output.args?.filePath ?? output.args?.path ?? ""
        const rel = path.replace(project.worktree + "/", "")
        if (rel && !SCOPE.some((re) => re.test(rel))) {
          throw new Error(
            `[scope] '${rel}' está fora do escopo do agente data-layer ` +
            `(src/db/**, prisma/**). Redirecione ao agente dono dessa pasta.`,
          )
        }
      }

      if (input.tool === "bash") {
        const cmd: string = output.args?.command ?? ""
        if (FORBIDDEN_BASH.some((re) => re.test(cmd))) {
          throw new Error(
            `[guard] comando bloqueado para data-layer: ${cmd}. ` +
            `Entrega/deploy é do orquestrador, sob pedido explícito.`,
          )
        }
      }
    },
  }
}
```

### Gate pós-edição / stop — `data-layer-gate.ts`

O OpenCode não tem um evento "Stop" idêntico ao do Claude Code. Materialize o gate como
verificação **após cada edição** (e/ou exponha um command de verificação que o
orquestrador roda antes de concluir):

```ts
import type { Plugin } from "@opencode-ai/plugin"

// Após editar arquivos do data-layer, roda o teste escopado; falha vira erro visível.
export const DataLayerGate: Plugin = async ({ project, $ }) => {
  return {
    "tool.execute.after": async (input, output) => {
      if (input.agent !== "data-layer") return
      if (input.tool !== "edit" && input.tool !== "write") return
      const res = await $`npm test -- src/db`.nothrow()
      if (res.exitCode !== 0) {
        throw new Error(
          `[gate] testes do domínio data-layer falharam — corrija antes de concluir.\n` +
          res.stdout + res.stderr,
        )
      }
    },
  }
}
```

> Nota: `$` é o shell embutido do contexto do plugin. Se a sua versão não o expõe, use
> `Bun.spawn`/`child_process`. Escope o teste ao domínio (não rode a suíte inteira a cada
> edição se o projeto for grande — prefira o command de verificação no fim).

### Reviewer read-only — `reviewer-readonly.ts`

```ts
import type { Plugin } from "@opencode-ai/plugin"

// O reviewer não pode mutar o repo. Bloqueia edit/write e bash mutável.
const MUTATING_BASH = [
  /git\s+(commit|push|add)/, /\brm\b/, /\bmv\b/, /\bcp\b/, /mkdir/,
  /chmod/, /\s>\s/, /\s>>\s/, /tee\s/, /sed\s+-i/, /npm\s+install/, /migrate/, /db\s+push/,
]

export const ReviewerReadonly: Plugin = async () => {
  return {
    "tool.execute.before": async (input, output) => {
      if (input.agent !== "reviewer") return
      if (["edit", "write", "patch"].includes(input.tool)) {
        throw new Error(`[reviewer] read-only: '${input.tool}' não é permitido. Reporte o achado, não edite.`)
      }
      if (input.tool === "bash") {
        const cmd: string = output.args?.command ?? ""
        if (MUTATING_BASH.some((re) => re.test(cmd))) {
          throw new Error(`[reviewer] comando mutável bloqueado: ${cmd}. Apenas inspeção/verificação read-only.`)
        }
      }
    },
  }
}
```

Registre os plugins no `opencode.json` (ou deixe-os em `.opencode/plugin/`, que o OpenCode
auto-carrega — confirme o comportamento na versão instalada):

```json
{ "plugin": ["./.opencode/plugin/data-layer-scope.ts", "./.opencode/plugin/reviewer-readonly.ts"] }
```

## Rules — `.opencode/rules/<regra>.md`
Mesmo conteúdo das rules do Claude Code. Como não há carregamento condicional nativo,
**referencie-as no corpo de cada agent** (`@.opencode/rules/...` ou colando os bullets).

## Commands — `.opencode/command/<comando>.md`
Frontmatter com `description`; corpo com fases e **Uso** (`/<comando> <args>`). Despacham
o orquestrador.

## Skills — `.opencode/skill/<nome>/SKILL.md`
Mesmo formato do Claude Code (frontmatter `name` + `description`, corpo guiado).

## Validação (Fase 6)
- `opencode.json` é JSON válido e referencia agents/plugins existentes.
- Cada `.ts` compila/importa sem erro e checa `input.agent` para não vazar entre agentes.
- Os regex de escopo casam os globs reais do domínio (teste mental: um path dentro e um
  fora).
- O reviewer não consegue editar nem rodar bash mutável.
