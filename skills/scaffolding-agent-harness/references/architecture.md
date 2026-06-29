# A "forma" comum do harness (independente de runtime)

A topologia abaixo é **fixa**. O que varia entre projetos é a *quantidade* de domínios e
os *nomes/escopos*; o que varia entre runtimes é só a **materialização** (ver
`claude-code-target.md` e `opencode-target.md`).

## Topologia

```
<harness>/
├── agents/
│   ├── <orquestrador>      # primário; coordena, não escreve código de produto
│   ├── <dominio-1>         # especialista de escopo fechado + hooks/plugins
│   ├── <dominio-2>
│   ├── ...                 # um por domínio real descoberto
│   └── <reviewer>          # read-only; último a ser chamado
├── hooks/ (CC) | plugin/ (OpenCode)
│   ├── <dominio-1>: pre-edit-scope, pre-bash-guard, post-edit-test, stop-<gate>
│   ├── <dominio-2>: ...
│   └── <reviewer>: bloqueia QUALQUER mutação do repo (read-only de verdade)
├── rules/
│   ├── <incondicional-1>   # constraints/segurança invioláveis do projeto
│   ├── <convencoes>        # convenções gerais que atravessam domínios
│   └── <dominio>/<regra>   # gotchas por domínio
├── skills/
│   └── <skill>/SKILL.md    # operações recorrentes e arriscadas do projeto
└── commands/
    └── <comando>           # despacham o orquestrador
```

## Papéis

### Orquestrador (sempre crie um)
Agente primário, é com quem o usuário fala. Coordena, **não edita código de produto**.
Corpo contém:
- **Mapa de agentes especializados** (tabela domínio → quando chamar), preenchido com os
  agents criados;
- **fluxo de trabalho:** clarificação → plano (decompor em fases/tasks com agente
  responsável e dependências; paralelo para independentes, sequência para dependentes;
  usar todos/`TodoWrite`) → execução via delegação → **revisão pelo reviewer** → entrega
  com resumo e saída real de testes/build;
- **Contratação de novos agentes:** se um pedido cai num domínio não coberto, avisa o
  usuário, pede OK, e cria o agent + hooks/plugins + rule novos seguindo este mesmo padrão;
- regra de ouro: **nunca peça ao usuário para rodar comandos** — toda ação executável por
  ferramenta é delegada e executada;
- lembrete de invocar a skill de segurança/guarda (se o projeto tiver uma) antes de
  delegar tarefas sensíveis.

Ferramentas mínimas: coordenação + delegação + leitura + bash (sem Edit/Write de produto).

### Agents de domínio (um por domínio real)
Especialista de **escopo fechado**: só mexe nas pastas/globs do seu domínio. Ferramentas:
leitura + edita/escreve + grep/glob + bash. O escopo é imposto pelos hooks/plugins, não
só pelo texto. Corpo: papel, responsabilidades, padrões do projeto, "NUNCA faça",
"Verificação antes de concluir" (comando real + evidência).

### Reviewer (sempre crie um)
**Read-only**, último chamado em toda tarefa que gera código. Sem Edit/Write. Audita o
diff contra as rules incondicionais, o CLAUDE.md e as rules de domínio; pode rodar
build/lint/test/typecheck mas **nada que mude o repo** (imposto por hook/plugin). Saída:
checklist por tema (segurança/constraints, arquitetura/fronteiras, convenções, testes) +
achados no formato `[SEVERIDADE] título / File: caminho:linha / Rule: qual / Detail / Fix`
com severidades **BLOQUEANTE / IMPORTANTE / SUGESTÃO**, terminando com Summary (contagem,
saída real dos comandos, veredito de merge). Evidência antes de afirmar: cole a saída
real, nunca declare verde sem ver.

## Os quatro gates de escopo (o que cada hook/plugin garante)

1. **pre-edit-scope** — bloqueia Edit/Write fora das pastas do domínio.
2. **pre-bash-guard** — bloqueia comandos fora do papel do agente (push/deploy/publish
   para todos os especialistas; mais o que for incoerente com o domínio).
3. **post-edit-test** — (só se há testes) roda o teste escopado ao domínio após editar.
4. **stop-gate** — gate de saída: roda o verificador real do domínio (test/build/validate
   verde) e impede o agente de concluir com vermelho.

O reviewer tem um quinto: **negação total de mutação** (bloqueia Edit/Write/MultiEdit e
qualquer Bash que escreva no repo — git que escreve, `rm/mv/cp/mkdir/chmod`, instalação
de deps, `>`/`>>`/`tee`/`sed -i`, migrate/db push).

## Princípios (não viole)

- **Derive, não copie.** Todo nome de domínio, glob, comando e regra tem origem
  rastreável neste projeto. Zero resíduo de outro projeto.
- **Escopo fechado por agent.** Os hooks/plugins de scope/guard tornam isso real.
- **Reviewer é read-only de verdade** — o hook/plugin impede mutação.
- **Gates de saída exigem verde real.**
- **Mínimo de ferramentas e de arquivos.** Menos, porém certo.
- **Idempotência.** Se já existe harness, estenda/atualize preservando customizações.
