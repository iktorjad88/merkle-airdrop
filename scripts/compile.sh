#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CONTRACT="$ROOT_DIR/contracts/MerkleAirdrop.sol"

solc --bin --abi "$CONTRACT"
