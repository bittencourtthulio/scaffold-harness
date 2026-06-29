# Exemplos

Este diretório é intencionalmente leve. **A skill gera o harness no projeto-alvo**, a
partir dos artefatos daquele projeto — não há um exemplo "universal" que faça sentido
versionar aqui sem virar hardcode (justamente o que a skill proíbe).

## Como ver a skill em ação

1. Abra um projeto que tenha um `CLAUDE.md` / `AGENTS.md` / `SPEC.md` / `PLAN.md`.
2. Instale a skill (ver README na raiz).
3. Peça: *"gere o harness de agentes deste projeto"*.
4. A skill roda a **Fase 0 (descoberta)**, mostra um plano com os domínios detectados, os
   agents/rules/commands que vai criar e o(s) runtime(s) alvo, e pede seu OK.
5. Após o OK, ela materializa `.claude/` e/ou `.opencode/`.

## O que esperar na saída (forma, não conteúdo fixo)

- Um **orquestrador** (primário).
- **Um agent por domínio real** detectado, com escopo fechado por hooks/plugins.
- Um **reviewer read-only**.
- **Rules** incondicionais + de domínio.
- **Commands** para implementar, revisar, diagnosticar/corrigir bug e entregar.
- **Skills** apenas onde o projeto justifica um procedimento guiado.

Os nomes dos domínios, os globs de escopo e os comandos de verificação são **sempre**
derivados do projeto onde a skill rodou.
