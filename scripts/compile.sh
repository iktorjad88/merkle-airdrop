#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CONTRACT="$ROOT_DIR/contracts/MerkleAirdrop.sol"
OUT_DIR="$ROOT_DIR/build"

if ! command -v solc >/dev/null 2>&1; then
  printf '%s\n' 'solc not found in PATH' >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
solc --version
solc --bin --abi "$CONTRACT" -o "$OUT_DIR" --overwrite
printf 'artifacts written to %s\n' "$OUT_DIR"
