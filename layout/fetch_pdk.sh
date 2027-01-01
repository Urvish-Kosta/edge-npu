#!/usr/bin/env bash
# Fetch the IHP SG13G2 platform files at a fixed commit of OpenROAD-flow-scripts and
# print the value to use for PLATFORM. usage: fetch_pdk.sh DIR
set -euo pipefail
commit=20253ba8421cf2d9e57001da128d8b7e37b40468
mkdir -p "$1"; cd "$1"
if [ "$(git rev-parse HEAD 2>/dev/null)" != "$commit" ] || [ ! -d flow/platforms/ihp-sg13g2 ]; then
  git init -q
  git config core.sparseCheckout true
  printf 'flow/platforms/ihp-sg13g2/\nflow/util/klayout*\n' > .git/info/sparse-checkout
  git fetch -q --depth 1 --filter=blob:none https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts "$commit"
  git checkout -q --detach FETCH_HEAD
fi
echo "$PWD/flow/platforms/ihp-sg13g2"
