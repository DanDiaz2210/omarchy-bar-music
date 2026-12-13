#!/usr/bin/env bash
set -euo pipefail

DEST_DIR="$HOME/.config/omarchy/bar/modules"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$DEST_DIR"
cp "$SCRIPT_DIR/music.qml" "$DEST_DIR/music.qml"
echo "✓ Copiado music.qml en $DEST_DIR/music.qml"

for cmd in playerctl cava; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "! Aviso: '$cmd' no está instalado. Instálalo con: sudo pacman -S --needed $cmd"
  fi
done

cat <<'EOF'

Siguiente paso:
1. Agrega el módulo en ~/.config/omarchy/shell.json dentro de bar.layout.left:

   {
     "id": "music",
     "type": "qml"
   }

2. Recarga la barra ejecutando:

   omarchy-restart-shell
EOF
