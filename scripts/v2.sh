#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
iverilog -g2012 -Iv2 -o "$tmp/sim" v2/master.sv v2/top.sv
for seed in {1..20}; do
  echo "seed $seed"
  timeout 60 vvp "$tmp/sim" +seed=$seed
done
python3 scripts/mutations.py
