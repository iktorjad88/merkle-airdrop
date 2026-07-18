# merkle-airdrop

Merkle airdrop for token distributions where each leaf binds an index, recipient, and amount. The contract stores a root and lets recipients claim once with a proof.

## Context

- The root is set at deployment and can be rotated by the admin.
- Claims are keyed by index; the leaf includes `msg.sender` to prevent proof reuse.
- The claim window and pause switch bound when claims can execute.

## Behavior

- `claim(index, amount, proof)` verifies `keccak256(abi.encode(index, account, amount))`.
- Proof pairs are sorted before hashing, so proof order is deterministic.
- A successful claim marks the index before transferring tokens.
- Batch claims process arrays in order and revert on the first failure.
- Custom errors report zero addresses, invalid windows, duplicate claims, and bad proofs.

## Usage

```solidity
bytes32[] memory proof = new bytes32[](2);
proof[0] = 0x...;
proof[1] = 0x...;
airdrop.claim(7, 1250e18, proof);
```

Compile and inspect ABI:

```sh
./scripts/compile.sh
```

## Caveats

- The token must be funded before claims open.
- Leaf encoding is fixed; changing it requires a new root and deployment.
- Admin can pause claims and recover remaining tokens after the deadline.
- No upgradeability or on-chain tree generation is included.

## Verification

- Run `solc --bin --abi contracts/MerkleAirdrop.sol` for a syntax check.
- See `docs/gas-storage-notes.md` for storage and gas notes.
