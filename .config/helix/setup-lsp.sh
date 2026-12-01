#!/usr/bin/env bash
# Instala os language servers usados em languages.toml.
# Os pacotes npm vão para a pasta global do node ativo (com nvm, rode de novo
# depois de trocar de versão do node).
set -euo pipefail

if ! command -v npm >/dev/null; then
  echo "npm não encontrado: instale o node (ex.: via nvm) e rode de novo." >&2
  exit 1
fi

echo "==> JS/TS + Vue"
npm install -g @vtsls/language-server @vue/language-server @vue/typescript-plugin

if ! command -v phpactor >/dev/null; then
  echo "aviso: phpactor não encontrado (LSP de PHP); instale à parte." >&2
fi

if command -v hx >/dev/null; then
  for lang in typescript vue php; do
    echo "==> hx --health $lang"
    hx --health "$lang" | sed -n '1,4p'
  done
fi
