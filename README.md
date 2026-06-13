# Proof Token + Merkle Airdrop

![Solidity](https://img.shields.io/badge/Solidity-363636?style=for-the-badge&logo=solidity&logoColor=white)
![Foundry](https://img.shields.io/badge/Foundry-2A2A2A?style=for-the-badge)
![Tests](https://img.shields.io/badge/tests-11%20passing-3FB950?style=for-the-badge)

A fixed-supply ERC-20 and a Merkle-proof airdrop distributor — built with Foundry,
fully tested (unit + revert + fuzz), with one-command deployment and Etherscan
verification on Sepolia.

## Verified on Sepolia

> ⏳ **Deployment pending.** Once the contracts are deployed to Sepolia and verified,
> their addresses and Etherscan links are recorded here and in
> [`deployments/sepolia.json`](deployments/sepolia.json).

| Contract | Address |
|----------|---------|
| ProofToken (PROOF) | _to be added after deployment_ |
| MerkleAirdrop | _to be added after deployment_ |

## How the airdrop works

1. An off-chain script builds a Merkle tree of `(address, amount)` leaves and
   publishes only the **root** on-chain (one 32-byte value, regardless of recipient count).
2. Each recipient submits a Merkle **proof**; the contract recomputes the leaf,
   verifies it against the root, marks the account claimed, and transfers the tokens.
3. Eligibility for thousands of addresses costs one storage slot — this is why
   real airdrops use Merkle distribution instead of an on-chain list.

## Build & test

```bash
forge build
forge test -vvv               # unit + revert tests
forge test --match-test testFuzz_NonMemberNeverClaims --fuzz-runs 5000   # fuzz the single-claim invariant
```

## Generate proofs

```bash
cd script/merkle && npm install
node generate.mjs             # edit the recipients array first
```

This writes `script/merkle/tree.json` containing the Merkle `root` and a `proof`
for each recipient. The off-chain leaf hashing (`@openzeppelin/merkle-tree`) is
byte-compatible with the on-chain hashing, so a proof generated here verifies
directly against the deployed `MerkleAirdrop`.

## Deploy

```bash
# Set MERKLE_ROOT (from tree.json) and AIRDROP_AMOUNT in your .env first.
source .env
forge script script/Deploy.s.sol:Deploy \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --account deployer \
  --broadcast --verify \
  --etherscan-api-key "$ETHERSCAN_API_KEY"
```

## Design notes

- **CEI ordering** in `claim` (mark-claimed before transfer) plus `SafeERC20` —
  reentrancy- and weird-token-safe without a reentrancy guard.
- **Immutable** `token` and `merkleRoot` — no admin can change eligibility post-deploy.
- **Custom errors** over `require` strings for gas + typed test assertions.
- **`verifyCalldata`** on the calldata proof avoids copying it into memory on every claim.
- Leaf hashing (`keccak256(bytes.concat(keccak256(abi.encode(account, amount))))`)
  is byte-compatible with OpenZeppelin's `@openzeppelin/merkle-tree`.

### What I'd add for production
A claim **deadline** + owner `sweep()` of unclaimed tokens, and a bitmap
(`claimedBitMap`) keyed by leaf index instead of an `address => bool` mapping to
cut per-claim gas. Left out here to keep the proof surface minimal.

## License

MIT
