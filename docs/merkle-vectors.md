# Merkle proof vectors

Leaf encoding:

```text
keccak256(abi.encode(index, account, amount))
```

Example set:

| Index | Account | Amount |
| --- | --- | --- |
| 0 | 0x1111111111111111111111111111111111111111 | 100 |
| 1 | 0x2222222222222222222222222222222222222222 | 250 |

Proof order is sorted by hash value at each level. A proof for index 0 contains the sibling leaf for index 1. A proof for index 1 contains the sibling leaf for index 0.

Check a proof on-chain with:

```solidity
airdrop.verifyClaim(0, account, 100, proof);
```

The example addresses are placeholders for local tests only.
