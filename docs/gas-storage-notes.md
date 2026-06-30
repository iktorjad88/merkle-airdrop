# Gas and storage notes

## Storage layout

- `token` is immutable and stored in bytecode.
- `merkleRoot`, `admin`, `claimStart`, `claimDeadline`, `paused`, and `totalClaimed` occupy normal storage slots.
- `_claimed` is a mapping keyed by claim index; each first claim writes one slot.
- The claim window fields use `uint64`, which keeps the window compact and bounded.

## Claim path

- A claim checks pause state, window bounds, zero amount, and duplicate index.
- The leaf is `keccak256(abi.encode(index, account, amount))`.
- Proof pairs are sorted before hashing, so callers do not need to track left and right positions.
- The index is marked claimed before the token transfer.
- Custom errors keep revert payloads smaller than string messages.

## Batch behavior

- `claimBatch` amortizes transaction overhead across several leaves.
- Any failed entry reverts the entire batch, including earlier successful writes.
- Keep batches modest so calldata and gas stay predictable.

## Operational notes

- Rotating the root does not reset already claimed indices.
- Recovery is blocked until `claimDeadline` has passed.
- Fund the contract before opening the claim window.
