# Deployment checklist

## Before deploy

- Compile with `solc --bin --abi contracts/MerkleAirdrop.sol`.
- Generate leaves as `keccak256(abi.encode(index, account, amount))`.
- Sort each proof pair by hash value before submitting.
- Confirm the token address and admin address are nonzero.
- Choose a claim start and deadline with start strictly before deadline.

## Deploy

- Deploy `MerkleAirdrop` with token, root, admin, start, and deadline.
- Transfer the airdrop token balance to the contract.
- Verify `merkleRoot`, `claimStart`, and `claimDeadline` on-chain.

## After deploy

- Run one small claim against a known proof.
- Check `isClaimed` for the consumed index.
- Pause claims if the root needs correction.
- Rotate the root and publish the new tree if needed.
- Recover remaining tokens only after the deadline.

## Verification

- Run `./scripts/compile.sh` and keep the ABI with the deployment record.
- Compare `remainingBalance` with the funded amount minus `totalClaimed`.
