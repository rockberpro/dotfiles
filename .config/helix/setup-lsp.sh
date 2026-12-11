#!/usr/bin/env bash
# Instala os language servers e debug adapters (DAP) usados em languages.toml.
# Os pacotes npm vão para a pasta global do node ativo (com nvm, rode de novo
# depois de trocar de versão do node). Os adaptadores DAP ficam em
# ~/.local/share/helix-dap, com wrappers em ~/.local/bin.
set -euo pipefail

DAP_DIR="$HOME/.local/share/helix-dap"
BIN_DIR="$HOME/.local/bin"
mkdir -p "$DAP_DIR" "$BIN_DIR"

warn() { echo "aviso: $*" >&2; }

# Baixa o asset mais recente de um release do GitHub cujo nome casa com o regex.
# uso: github_asset <owner/repo> <regex> <destino>
github_asset() {
  local repo="$1" pattern="$2" dest="$3" url
  url=$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" |
    grep -oE '"browser_download_url": *"[^"]+"' |
    sed -E 's/.*"(https[^"]+)"/\1/' |
    grep -E "$pattern" | head -n1) || true
  if [ -z "$url" ]; then
    warn "asset '$pattern' não encontrado em $repo"
    return 1
  fi
  curl -fsSL "$url" -o "$dest"
}

write_wrapper() {
  printf '#!/bin/sh\n%s\n' "$2" >"$BIN_DIR/$1"
  chmod +x "$BIN_DIR/$1"
}

if ! command -v npm >/dev/null; then
  echo "npm não encontrado: instale o node (ex.: via nvm) e rode de novo." >&2
  exit 1
fi

echo "==> JS/TS + Vue"
npm install -g @vtsls/language-server @vue/language-server @vue/typescript-plugin

# O bash-language-server usa o shellcheck para os diagnósticos, se existir.
echo "==> LSP: bash-language-server (Bash)"
npm install -g bash-language-server
command -v shellcheck >/dev/null || warn "shellcheck não encontrado (diagnósticos de bash): sudo apt install shellcheck"

echo "==> LSP: marksman (Markdown)"
if ! command -v marksman >/dev/null; then
  if github_asset artempyanykh/marksman 'marksman-linux-x64$' "$BIN_DIR/marksman"; then
    chmod +x "$BIN_DIR/marksman"
  fi
fi

if ! command -v phpactor >/dev/null; then
  warn "phpactor não encontrado (LSP de PHP); instale à parte."
fi

# Testa executando, não com command -v: o rustup cria um proxy rust-analyzer
# em ~/.cargo/bin que existe mesmo sem o componente instalado.
echo "==> LSP: rust-analyzer (Rust)"
if ! rust-analyzer --version >/dev/null 2>&1; then
  if command -v rustup >/dev/null; then
    rustup component add rust-analyzer || warn "falha ao instalar rust-analyzer via rustup."
  else
    warn "rust-analyzer não encontrado: instale o rustup e rode 'rustup component add rust-analyzer'."
  fi
fi

# O node usado pelos wrappers é resolvido no momento da execução (PATH).
echo "==> DAP: php-debug (PHP)"
tmp=$(mktemp -d)
if github_asset xdebug/vscode-php-debug '\.vsix$' "$tmp/php-debug.vsix"; then
  rm -rf "$DAP_DIR/php-debug"
  unzip -q "$tmp/php-debug.vsix" 'extension/*' -d "$tmp/php-debug"
  mv "$tmp/php-debug/extension" "$DAP_DIR/php-debug"
  write_wrapper php-debug-adapter "exec node \"$DAP_DIR/php-debug/out/phpDebug.js\" \"\$@\""
fi

echo "==> DAP: js-debug (JS/TS)"
if github_asset microsoft/vscode-js-debug 'js-debug-dap-v.*\.tar\.gz$' "$tmp/js-debug.tar.gz"; then
  rm -rf "$DAP_DIR/js-debug"
  mkdir -p "$tmp/js-debug"
  tar -xzf "$tmp/js-debug.tar.gz" -C "$tmp/js-debug"
  mv "$tmp/js-debug/js-debug" "$DAP_DIR/js-debug"
  write_wrapper js-debug-dap "exec node \"$DAP_DIR/js-debug/src/dapDebugServer.js\" \"\$@\""
fi
rm -rf "$tmp"

echo "==> DAP: debugpy (Python)"
if command -v uv >/dev/null; then
  uv venv --quiet "$DAP_DIR/debugpy"
  uv pip install --quiet --python "$DAP_DIR/debugpy/bin/python" debugpy
  write_wrapper debugpy-adapter "exec \"$DAP_DIR/debugpy/bin/python\" -m debugpy.adapter \"\$@\""
else
  warn "uv não encontrado: debugpy não instalado."
fi

echo "==> DAP: lldb-dap (Rust/C/C++)"
if ! command -v lldb-dap >/dev/null; then
  lldb_bin=$(ls /usr/bin/lldb-dap-* /usr/lib/llvm-*/bin/lldb-dap 2>/dev/null | sort -V | tail -n1 || true)
  if [ -n "$lldb_bin" ]; then
    ln -sf "$lldb_bin" "$BIN_DIR/lldb-dap"
  else
    warn "lldb-dap não encontrado: sudo apt install lldb"
  fi
fi

echo "==> LSP + DAP: gopls, dlv (Go)"
if command -v go >/dev/null; then
  go install golang.org/x/tools/gopls@latest || warn "falha ao instalar gopls."
  go install github.com/go-delve/delve/cmd/dlv@latest || warn "falha ao instalar dlv."
  case ":$PATH:" in
    *":$(go env GOPATH)/bin:"*) ;;
    *) warn "adicione $(go env GOPATH)/bin ao PATH (gopls, dlv)." ;;
  esac
else
  warn "go não encontrado: gopls e dlv não instalados."
fi

echo "==> LSP: clangd (C/C++)"
command -v clangd >/dev/null || warn "clangd não encontrado: sudo apt install clangd"

if command -v hx >/dev/null; then
  for lang in typescript vue php javascript python rust go c bash markdown; do
    echo "==> hx --health $lang"
    hx --health "$lang" | sed -n '1,4p'
  done
fi
