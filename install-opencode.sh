#!/usr/bin/env bash
# install-opencode.sh — instala a skill `scaffolding-agent-harness` num projeto OpenCode.
#
# Copia a skill deste repositório para `.opencode/skill/` do projeto-alvo, de modo que
# o agente do OpenCode possa invocá-la para gerar o harness.
#
# Uso (a partir da raiz do projeto-alvo):
#   curl -fsSL https://raw.githubusercontent.com/bittencourtthulio/scaffold-harness/main/install-opencode.sh | bash
# ou, com o repo já clonado:
#   ./install-opencode.sh /caminho/do/projeto-alvo
set -euo pipefail

REPO="bittencourtthulio/scaffold-harness"
BRANCH="main"
SKILL_PATH="skills/scaffolding-agent-harness"
TARGET_DIR="${1:-$(pwd)}"
DEST="$TARGET_DIR/.opencode/skill/scaffolding-agent-harness"

echo "==> Instalando scaffolding-agent-harness em: $DEST"

if [ -d "$(dirname "$0")/$SKILL_PATH" ] && [ "$(basename "$0")" = "install-opencode.sh" ] && [ -f "$(dirname "$0")/$SKILL_PATH/SKILL.md" ]; then
  # Execução a partir de um clone local.
  SRC="$(cd "$(dirname "$0")" && pwd)/$SKILL_PATH"
  echo "==> Fonte local: $SRC"
  mkdir -p "$DEST"
  cp -R "$SRC/." "$DEST/"
else
  # Execução via curl | bash — baixa um tarball do repositório.
  echo "==> Baixando skill de github.com/$REPO@$BRANCH"
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" -o "$TMP/repo.tar.gz"
  tar -xzf "$TMP/repo.tar.gz" -C "$TMP"
  EXTRACTED="$(find "$TMP" -maxdepth 1 -type d -name 'scaffold-harness-*' | head -1)"
  mkdir -p "$DEST"
  cp -R "$EXTRACTED/$SKILL_PATH/." "$DEST/"
fi

echo "==> Pronto. Skill instalada em .opencode/skill/scaffolding-agent-harness/"
echo "    No OpenCode, peça: \"gere o harness de agentes deste projeto\"."
