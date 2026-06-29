# Alvo: Claude Code (`.claude/`)

Como materializar a "forma" (ver `architecture.md`) no runtime do Claude Code.

```
.claude/
├── agents/<nome>.md
├── hooks/<dominio>/*.sh  e  hooks/<reviewer>/pre-tool-use.sh
├── rules/<incondicional>.md  e  rules/<dominio>/<regra>.md
├── skills/<skill>/SKILL.md
└── commands/<comando>.md
```

## Agents — `.claude/agents/<nome>.md`

**Frontmatter (YAML):**
- `name`: kebab-case, o nome do domínio.
- `description`: quando o agente deve ser usado — cite as **pastas/globs reais** e, se há
  PLAN, as tasks que cobre. Estilo "Use para … Use proativamente ao tocar `<glob>`."
- `tools`: mínimo necessário.
  - Especialistas que escrevem: `Read, Edit, Write, Grep, Glob, Bash`.
  - Orquestrador: `Read, Bash, Agent, TodoWrite` (coordena, não edita código).
  - Reviewer: `Read, Grep, Glob, Bash` (sem Edit/Write).
- `model`: por custo/risco. Raciocínio pesado/arriscado → modelo mais forte;
  coordenação/review → intermediário. Sem base para decidir → omita (herda da sessão) ou
  use o que `$ARGUMENTS` pedir.
- `hooks`: declare inline apontando para
  `$CLAUDE_PROJECT_DIR/.claude/hooks/<dominio>/<arquivo>.sh`, com matchers certos
  (`Bash`, `Edit|Write`, `Stop`). Espelhe exatamente os arquivos criados.

Exemplo de frontmatter de um agent de domínio:

```yaml
---
name: data-layer
description: >
  Use para mudanças em modelos, migrations e acesso a dados. Use proativamente ao
  tocar `src/db/**`, `prisma/**`. Cobre as tasks de persistência do PLAN.
tools: Read, Edit, Write, Grep, Glob, Bash
hooks:
  PreToolUse:
    - matcher: "Edit|Write"
      command: "$CLAUDE_PROJECT_DIR/.claude/hooks/data-layer/pre-edit-scope.sh"
    - matcher: "Bash"
      command: "$CLAUDE_PROJECT_DIR/.claude/hooks/data-layer/pre-bash-guard.sh"
  PostToolUse:
    - matcher: "Edit|Write"
      command: "$CLAUDE_PROJECT_DIR/.claude/hooks/data-layer/post-edit-test.sh"
  Stop:
    - command: "$CLAUDE_PROJECT_DIR/.claude/hooks/data-layer/stop-test.sh"
---
```

**Corpo (markdown):** papel, skills a carregar antes, responsabilidades, padrões do
projeto, "NUNCA faça" (violações do domínio), "Verificação antes de concluir" (comando
real + evidência). Para o orquestrador e o reviewer, ver `architecture.md`.

## Hooks — `.claude/hooks/<dominio>/*.sh`

Todos: `#!/usr/bin/env bash`, comentário-cabeçalho, parse do JSON do stdin pelo método
detectado na Fase 0 (`jq`/`python3`/fallback), `exit 2` para **bloquear** (mensagem clara
no stderr explicando o porquê e para qual agente redirecionar), `exit 0` para permitir.

### `pre-edit-scope.sh` — PreToolUse(Edit|Write)
Extrai `tool_input.file_path`; se vazio, `exit 0`. Se casa com os **globs do domínio**,
`exit 0`; senão `exit 2` dizendo qual agente cuida daquele path.

```bash
#!/usr/bin/env bash
# pre-edit-scope.sh — bloqueia Edit/Write fora do escopo do domínio <data-layer>.
set -uo pipefail
input="$(cat)"
path="$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')"
[ -z "$path" ] && exit 0
case "$path" in
  src/db/*|prisma/*) exit 0 ;;
  *) echo "[scope] '$path' está fora do escopo do agente data-layer (src/db/**, prisma/**). Redirecione ao agente dono dessa pasta." >&2; exit 2 ;;
esac
```

### `pre-bash-guard.sh` — PreToolUse(Bash)
Extrai `tool_input.command`. Bloqueia comandos **fora do papel**: tipicamente `git
push`/deploy/publish para todos os especialistas; mais o que for incoerente com o domínio.
Derive os padrões do projeto.

```bash
#!/usr/bin/env bash
# pre-bash-guard.sh — bloqueia comandos fora do papel do agente.
set -uo pipefail
cmd="$(cat | jq -r '.tool_input.command // empty')"
case "$cmd" in
  *"git push"*|*"npm publish"*|*"vercel "*|*"deploy"*)
    echo "[guard] comando bloqueado para este agente: $cmd. Entrega/deploy é responsabilidade do orquestrador sob pedido explícito." >&2; exit 2 ;;
esac
exit 0
```

### `post-edit-test.sh` — PostToolUse(Edit|Write), só se há testes
Roda o comando de teste **escopado** ao domínio. Use `set -uo pipefail` (não `-e`).
Mostre falha de forma útil; o gate forte fica no Stop.

### `stop-<gate>.sh` — Stop
Roda o verificador real do domínio (`test`/`build`/`validate` conforme o domínio) e dá
`exit 2` se falhar.

```bash
#!/usr/bin/env bash
# stop-test.sh — gate de saída do domínio: testes verdes antes de concluir.
set -uo pipefail
if ! npm test -- src/db 2>&1; then
  echo "[stop] testes do domínio data-layer falharam — não conclua com vermelho." >&2
  exit 2
fi
exit 0
```

### Reviewer — `.claude/hooks/<reviewer>/pre-tool-use.sh` — PreToolUse (sem matcher)
Bloqueia `Edit|Write|MultiEdit|NotebookEdit` e qualquer Bash que **mute** o repo (git que
escreve, `rm/mv/cp/mkdir/chmod`, instalação de deps, `>`/`>>`/`tee`/`sed -i`, migrate/db
push). Permite só inspeção read-only e os runners de verificação.

```bash
#!/usr/bin/env bash
# pre-tool-use.sh (reviewer) — read-only de verdade: nega qualquer mutação do repo.
set -uo pipefail
input="$(cat)"
tool="$(printf '%s' "$input" | jq -r '.tool_name // empty')"
case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    echo "[reviewer] read-only: '$tool' não é permitido. Reporte o achado, não edite." >&2; exit 2 ;;
esac
if [ "$tool" = "Bash" ]; then
  cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // empty')"
  case "$cmd" in
    *"git commit"*|*"git push"*|*"git add"*|*" rm "*|*" mv "*|*" cp "*|*"mkdir "*|*"chmod "*|*" > "*|*" >> "*|*"tee "*|*"sed -i"*|*"npm install"*|*"migrate"*|*"db push"*)
      echo "[reviewer] comando mutável bloqueado: $cmd. Apenas inspeção/verificação read-only." >&2; exit 2 ;;
  esac
fi
exit 0
```

`chmod +x` em todos os `.sh` (via Bash). Garanta que os caminhos no frontmatter batem
exatamente com os arquivos criados.

## Rules — `.claude/rules/`
Ver Fase 3 do SKILL.md. Arquivos `.md` com título curto, bullets densos, links `[[nome]]`.

## Skills — `.claude/skills/<nome>/SKILL.md`
Frontmatter `name` + `description` (gatilhos concretos); corpo "Quando usar"/"Quando NÃO
usar", procedimento, red flags ✅/🚩, exemplo input→output, checklist. Material em
`references/`.

## Commands — `.claude/commands/<nome>.md`
Frontmatter `description`; corpo com fases, **Uso** (`/<comando> <args>`), agentes/refs
envolvidos. Despacham o orquestrador. Nada de passos manuais para o usuário.

## Validação (Fase 6)
Teste um hook de scope com JSON de exemplo no stdin:

```bash
echo '{"tool_input":{"file_path":"src/db/x.ts"}}' | .claude/hooks/data-layer/pre-edit-scope.sh; echo "esperado 0 → $?"
echo '{"tool_input":{"file_path":"src/ui/x.tsx"}}' | .claude/hooks/data-layer/pre-edit-scope.sh; echo "esperado 2 → $?"
```
