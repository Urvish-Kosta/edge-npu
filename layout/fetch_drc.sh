#!/usr/bin/env bash
# Fetch IHP's rule decks at a fixed commit and print the value to use for IHP_DRC.
set -euo pipefail
commit=e73adb4045731ddec21634146d536380057f6a26
mkdir -p "$1"; cd "$1"
if [ "$(git rev-parse HEAD 2>/dev/null)" != "$commit" ]; then
  git init -q
  git config core.sparseCheckout true
  echo 'ihp-sg13g2/libs.tech/klayout/tech/drc/' > .git/info/sparse-checkout
  git fetch -q --depth 1 --filter=blob:none https://github.com/IHP-GmbH/IHP-Open-PDK "$commit"
  git checkout -q --detach FETCH_HEAD
fi
echo "$PWD/ihp-sg13g2/libs.tech/klayout/tech/drc"
