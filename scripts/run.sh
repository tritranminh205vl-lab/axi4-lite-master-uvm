#!/usr/bin/env bash
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for bug in {0..10}; do
  iverilog -g2012 -Itb -DBUG_ID=$bug -o "$tmp/sim" rtl/*.sv tb/top.sv
  if ((bug==0)); then
    for seed in {1..20}; do
      echo "seed $seed"
      vvp "$tmp/sim" +seed=$seed +n=564
    done
  else
    if vvp "$tmp/sim" > "$tmp/log"; then echo "escaped $bug"; exit 1; fi
    echo "mutation $bug"
    grep FATAL "$tmp/log"
  fi
done
