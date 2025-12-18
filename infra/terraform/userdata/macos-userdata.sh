#!/bin/bash
set -euo pipefail

# Prepara entorno para builds de ejecutables Python
exec >> /var/log/user-data.log 2>&1
echo "==> Iniciando bootstrap macOS $(date -Is)"

# Homebrew
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> /Users/ec2-user/.zprofile
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

brew update
brew install python@3 git awscli pyinstaller || true

echo "==> Bootstrap finalizado $(date -Is)"
