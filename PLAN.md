# EVM Token + Merkle Airdrop — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a small, production-grade EVM mini-system — a fixed-supply ERC-20 token and a Merkle-proof airdrop distributor — fully tested, deployed and verified on a public testnet, as a credible on-chain portfolio proof.

**Architecture:** `ProofToken` is a minimal fixed-supply ERC-20 with EIP-2612 permit. `MerkleAirdrop` holds a token allocation and lets eligible addresses claim a fixed amount by submitting a Merkle proof against an immutable root (the canonical Uniswap-style distributor pattern, OpenZeppelin v5). An off-chain Node script builds the Merkle tree and proofs with `@openzeppelin/merkle-tree`, which is byte-compatible with the on-chain leaf hashing.

**Tech Stack:** Foundry (forge/cast), Solidity 0.8.24, OpenZeppelin Contracts v5, forge-std, `@openzeppelin/merkle-tree` (Node), Sepolia testnet + Etherscan verification.

**Working names (rename freely):** repo/dir `evm-token-airdrop`, token `Proof Token` / `PROOF`.

---

## Prerequisites (one-time, outside the task loop)

- **Foundry installed:** `curl -L https://foundry.paradigm.xyz | bash && foundryup`. Verify: `forge --version`.
- **Node 18+** for the Merkle script. Verify: `node --version`.
- **A testnet RPC URL** (Alchemy/Infura free tier) → env `SEPOLIA_RPC_URL`.
- **An Etherscan API key** (free) → env `ETHERSCAN_API_KEY`.
- **Sepolia test ETH** in your deployer address (e.g. a faucet). Only needed at Task 8.

Keep secrets in a local `.env` (git-ignored). Never commit a private key.

---

## File Structure

| File | Responsibility |
|------|----------------|
| `foundry.toml` | Compiler, remappings, RPC + Etherscan config |
| `src/ProofToken.sol` | Fixed-supply ERC-20 + permit |
| `src/MerkleAirdrop.sol` | Merkle-proof claim distributor |
| `test/ProofToken.t.sol` | Token unit tests |
| `test/MerkleAirdrop.t.sol` | Airdrop unit + revert + fuzz tests |
| `script/Deploy.s.sol` | Deploys token + airdrop, funds the airdrop |
| `script/merkle/generate.mjs` | Off-chain Merkle tree + proofs generator |
| `.env.example` | Documents required env vars |
| `README.md` | Overview, verified addresses, claim guide, design notes |
| `.github/workflows/ci.yml` | Runs `forge test` on push |

---

## Task 1: Initialize the Foundry project

**Files:**
- Create: `foundry.toml`, `.gitignore`, `.env.example`
- Run: `forge init`, `forge install`

- [ ] **Step 1: Init Foundry in this directory**

```bash
cd /home/pooria/projects/evm-token-airdrop
forge init --force .
rm -f src/Counter.sol test/Counter.t.sol script/Counter.s.sol
```

- [ ] **Step 2: Install OpenZeppelin contracts**

```bash
forge install OpenZeppelin/openzeppelin-contracts --no-commit
```
Expected: `lib/openzeppelin-contracts/` appears.

- [ ] **Step 3: Write `foundry.toml`**

```toml
[profile.default]
src = "src"
out = "out"
libs = ["lib"]
solc = "0.8.24"
optimizer = true
optimizer_runs = 200
remappings = ["@openzeppelin/contracts/=lib/openzeppelin-contracts/contracts/"]

[rpc_endpoints]
sepolia = "${SEPOLIA_RPC_URL}"

[etherscan]
sepolia = { key = "${ETHERSCAN_API_KEY}" }
```

- [ ] **Step 4: Write `.env.example`**

```bash
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/your-key
ETHERSCAN_API_KEY=your-etherscan-key
MERKLE_ROOT=0x0000000000000000000000000000000000000000000000000000000000000000
AIRDROP_AMOUNT=150000000000000000000
```

- [ ] **Step 5: Append secrets to `.gitignore`**

Append these lines to `.gitignore`:
```
.env
broadcast/
cache/
out/
```

- [ ] **Step 6: Verify it compiles and commit**

```bash
forge build
git add -A
git commit -m "chore: scaffold Foundry project with OpenZeppelin"
```
Expected: `forge build` succeeds (no contracts yet, just compiles libs).

---

## Task 2: ProofToken — fixed-supply ERC-20 with permit

**Files:**
- Create: `src/ProofToken.sol`
- Test: `test/ProofToken.t.sol`

- [ ] **Step 1: Write the failing test** (`test/ProofToken.t.sol`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ProofToken} from "../src/ProofToken.sol";

contract ProofTokenTest is Test {
    ProofToken token;
    address deployer = address(this);

    function setUp() public {
        token = new ProofToken(1_000_000e18);
    }

    function test_Metadata() public view {
        assertEq(token.name(), "Proof Token");
        assertEq(token.symbol(), "PROOF");
        assertEq(token.decimals(), 18);
    }

    function test_MintsFullSupplyToDeployer() public view {
        assertEq(token.totalSupply(), 1_000_000e18);
        assertEq(token.balanceOf(deployer), 1_000_000e18);
    }

    function test_Transfer() public {
        address bob = makeAddr("bob");
        token.transfer(bob, 100e18);
        assertEq(token.balanceOf(bob), 100e18);
        assertEq(token.balanceOf(deployer), 1_000_000e18 - 100e18);
    }

    function test_HasPermitDomainSeparator() public view {
        assertTrue(token.DOMAIN_SEPARATOR() != bytes32(0));
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `forge test --match-contract ProofTokenTest`
Expected: FAIL — `ProofToken` source not found / does not compile.

- [ ] **Step 3: Write the minimal implementation** (`src/ProofToken.sol`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";

/// @title ProofToken
/// @notice Fixed-supply ERC-20 with EIP-2612 permit. Entire supply is minted to
///         the deployer at construction; there is no further minting.
contract ProofToken is ERC20, ERC20Permit {
    constructor(uint256 initialSupply)
        ERC20("Proof Token", "PROOF")
        ERC20Permit("Proof Token")
    {
        _mint(msg.sender, initialSupply);
    }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `forge test --match-contract ProofTokenTest -vv`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add src/ProofToken.sol test/ProofToken.t.sol
git commit -m "feat: fixed-supply ERC-20 with EIP-2612 permit"
```

---

## Task 3: MerkleAirdrop — happy-path claim

**Files:**
- Create: `src/MerkleAirdrop.sol`
- Test: `test/MerkleAirdrop.t.sol`

> **Leaf encoding (must match off-chain):** `leaf = keccak256(bytes.concat(keccak256(abi.encode(account, amount))))`. This is exactly what `@openzeppelin/merkle-tree`'s `StandardMerkleTree.of(values, ["address","uint256"])` produces, and OZ's `MerkleProof.verify` uses commutative (sorted-pair) hashing for internal nodes.

- [ ] **Step 1: Write the failing test** (`test/MerkleAirdrop.t.sol`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ProofToken} from "../src/ProofToken.sol";
import {MerkleAirdrop} from "../src/MerkleAirdrop.sol";

contract MerkleAirdropTest is Test {
    ProofToken token;
    MerkleAirdrop airdrop;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    uint256 aliceAmount = 100e18;
    uint256 bobAmount = 50e18;

    bytes32 leafAlice;
    bytes32 leafBob;
    bytes32 root;

    function setUp() public {
        // Build a 2-leaf tree inline, mirroring OZ StandardMerkleTree leaf hashing.
        leafAlice = keccak256(bytes.concat(keccak256(abi.encode(alice, aliceAmount))));
        leafBob = keccak256(bytes.concat(keccak256(abi.encode(bob, bobAmount))));
        root = _hashPair(leafAlice, leafBob);

        token = new ProofToken(1_000_000e18);
        airdrop = new MerkleAirdrop(token, root);
        token.transfer(address(airdrop), aliceAmount + bobAmount);
    }

    // Commutative (sorted) pair hash — matches OpenZeppelin MerkleProof.
    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b ? keccak256(abi.encodePacked(a, b)) : keccak256(abi.encodePacked(b, a));
    }

    function _proofForAlice() internal view returns (bytes32[] memory p) {
        p = new bytes32[](1);
        p[0] = leafBob; // sibling
    }

    function _proofForBob() internal view returns (bytes32[] memory p) {
        p = new bytes32[](1);
        p[0] = leafAlice;
    }

    function test_ClaimTransfersTokensAndMarksClaimed() public {
        airdrop.claim(alice, aliceAmount, _proofForAlice());
        assertEq(token.balanceOf(alice), aliceAmount);
        assertTrue(airdrop.hasClaimed(alice));
    }

    function test_TwoDistinctAccountsCanBothClaim() public {
        airdrop.claim(alice, aliceAmount, _proofForAlice());
        airdrop.claim(bob, bobAmount, _proofForBob());
        assertEq(token.balanceOf(alice), aliceAmount);
        assertEq(token.balanceOf(bob), bobAmount);
        assertEq(token.balanceOf(address(airdrop)), 0);
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `forge test --match-contract MerkleAirdropTest`
Expected: FAIL — `MerkleAirdrop` not found.

- [ ] **Step 3: Write the minimal implementation** (`src/MerkleAirdrop.sol`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {MerkleProof} from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";

/// @title MerkleAirdrop
/// @notice Distributes a fixed token allocation to addresses proven to be in an
///         immutable Merkle tree. Each account may claim exactly once.
contract MerkleAirdrop {
    using SafeERC20 for IERC20;

    IERC20 public immutable token;
    bytes32 public immutable merkleRoot;

    mapping(address => bool) public hasClaimed;

    event Claimed(address indexed account, uint256 amount);

    error AlreadyClaimed();
    error InvalidProof();

    constructor(IERC20 _token, bytes32 _merkleRoot) {
        token = _token;
        merkleRoot = _merkleRoot;
    }

    /// @param account The eligible recipient (also the leaf key).
    /// @param amount  The exact allocation encoded in the leaf.
    /// @param proof   Merkle proof for (account, amount) against `merkleRoot`.
    function claim(address account, uint256 amount, bytes32[] calldata proof) external {
        if (hasClaimed[account]) revert AlreadyClaimed();

        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(account, amount))));
        if (!MerkleProof.verify(proof, merkleRoot, leaf)) revert InvalidProof();

        // Effects before interaction (CEI) — guards against reentrancy.
        hasClaimed[account] = true;
        token.safeTransfer(account, amount);

        emit Claimed(account, amount);
    }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `forge test --match-contract MerkleAirdropTest -vv`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add src/MerkleAirdrop.sol test/MerkleAirdrop.t.sol
git commit -m "feat: Merkle-proof airdrop distributor with single-claim guard"
```

---

## Task 4: MerkleAirdrop — revert paths

**Files:**
- Modify: `test/MerkleAirdrop.t.sol` (add tests)

- [ ] **Step 1: Add failing revert tests** (append inside `MerkleAirdropTest`)

```solidity
    function test_RevertWhen_ClaimedTwice() public {
        airdrop.claim(alice, aliceAmount, _proofForAlice());
        vm.expectRevert(MerkleAirdrop.AlreadyClaimed.selector);
        airdrop.claim(alice, aliceAmount, _proofForAlice());
    }

    function test_RevertWhen_ProofInvalid() public {
        bytes32[] memory bad = new bytes32[](1);
        bad[0] = bytes32(uint256(1));
        vm.expectRevert(MerkleAirdrop.InvalidProof.selector);
        airdrop.claim(alice, aliceAmount, bad);
    }

    function test_RevertWhen_AmountTampered() public {
        vm.expectRevert(MerkleAirdrop.InvalidProof.selector);
        airdrop.claim(alice, aliceAmount + 1, _proofForAlice());
    }

    function test_RevertWhen_AccountNotInTree() public {
        address mallory = makeAddr("mallory");
        vm.expectRevert(MerkleAirdrop.InvalidProof.selector);
        airdrop.claim(mallory, aliceAmount, _proofForAlice());
    }
```

- [ ] **Step 2: Run the tests**

Run: `forge test --match-contract MerkleAirdropTest -vv`
Expected: PASS (6 tests total) — implementation already satisfies them.

- [ ] **Step 3: Commit**

```bash
git add test/MerkleAirdrop.t.sol
git commit -m "test: cover double-claim, bad proof, tampered amount, non-member"
```

---

## Task 5: MerkleAirdrop — fuzz the single-claim invariant

**Files:**
- Modify: `test/MerkleAirdrop.t.sol` (add a fuzz test)

- [ ] **Step 1: Add the fuzz test** (append inside `MerkleAirdropTest`)

```solidity
    /// Any non-member address with any amount/proof must never receive tokens.
    function testFuzz_NonMemberNeverClaims(address who, uint256 amount, bytes32 sibling) public {
        vm.assume(who != alice && who != bob);
        bytes32[] memory proof = new bytes32[](1);
        proof[0] = sibling;

        uint256 before = token.balanceOf(who);
        try airdrop.claim(who, amount, proof) {
            // If it didn't revert, it must not have paid out.
            assertEq(token.balanceOf(who), before);
        } catch {
            assertEq(token.balanceOf(who), before);
        }
    }
```

- [ ] **Step 2: Run with more fuzz runs**

Run: `forge test --match-test testFuzz_NonMemberNeverClaims --fuzz-runs 5000 -vv`
Expected: PASS — no counterexample.

- [ ] **Step 3: Commit**

```bash
git add test/MerkleAirdrop.t.sol
git commit -m "test: fuzz that non-members can never extract tokens"
```

---

## Task 6: Off-chain Merkle tree generator

**Files:**
- Create: `script/merkle/generate.mjs`, `script/merkle/package.json`

- [ ] **Step 1: Add a minimal package + dependency**

Create `script/merkle/package.json`:
```json
{
  "name": "merkle-gen",
  "type": "module",
  "private": true,
  "dependencies": {
    "@openzeppelin/merkle-tree": "^1.0.7"
  }
}
```
Then:
```bash
cd script/merkle && npm install && cd ../..
```

- [ ] **Step 2: Write the generator** (`script/merkle/generate.mjs`)

```js
import { StandardMerkleTree } from "@openzeppelin/merkle-tree";
import { writeFileSync } from "node:fs";

// [recipient, amount in wei as a decimal string]
const values = [
  ["0x70997970C51812dc3A010C7d01b50e0d17dc79C8", "100000000000000000000"],
  ["0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", "50000000000000000000"],
];

const tree = StandardMerkleTree.of(values, ["address", "uint256"]);

const out = { root: tree.root, claims: {} };
for (const [i, v] of tree.entries()) {
  out.claims[v[0]] = { amount: v[1], proof: tree.getProof(i) };
}

writeFileSync(new URL("./tree.json", import.meta.url), JSON.stringify(out, null, 2));
console.log("Merkle root:", tree.root);
console.log("Wrote script/merkle/tree.json");
```

- [ ] **Step 3: Generate and eyeball the output**

Run:
```bash
node script/merkle/generate.mjs
cat script/merkle/tree.json
```
Expected: prints a `0x…` root and writes `tree.json` with a `proof` array per address.

- [ ] **Step 4: Cross-check on-chain ↔ off-chain (sanity test)**

Add a temporary test that pastes the generated `root` and one `proof` from `tree.json` and asserts a claim succeeds against a real `ProofToken`. Run it once:

Run: `forge test --match-test test_RealProofFromScript -vv`
Expected: PASS — confirms the JS tree and Solidity leaf hashing agree.

> If you skip the temporary test, at minimum diff one leaf by hand: the JS `root` must equal `_hashPair(leafAlice, leafBob)` for the same two values.

- [ ] **Step 5: Ignore generated artifacts and commit**

Append to `.gitignore`:
```
script/merkle/node_modules/
script/merkle/tree.json
```
```bash
git add script/merkle/generate.mjs script/merkle/package.json .gitignore
git commit -m "feat: off-chain Merkle tree + proof generator"
```

---

## Task 7: Deployment script

**Files:**
- Create: `script/Deploy.s.sol`

- [ ] **Step 1: Write the deploy script** (`script/Deploy.s.sol`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ProofToken} from "../src/ProofToken.sol";
import {MerkleAirdrop} from "../src/MerkleAirdrop.sol";

contract Deploy is Script {
    function run() external {
        uint256 supply = 1_000_000e18;
        bytes32 root = vm.envBytes32("MERKLE_ROOT");
        uint256 airdropAmount = vm.envOr("AIRDROP_AMOUNT", uint256(150e18));

        vm.startBroadcast();
        ProofToken token = new ProofToken(supply);
        MerkleAirdrop airdrop = new MerkleAirdrop(token, root);
        token.transfer(address(airdrop), airdropAmount);
        vm.stopBroadcast();

        console2.log("ProofToken:   ", address(token));
        console2.log("MerkleAirdrop:", address(airdrop));
    }
}
```

- [ ] **Step 2: Dry-run against a local fork**

```bash
source .env
forge script script/Deploy.s.sol:Deploy --rpc-url "$SEPOLIA_RPC_URL"
```
Expected: simulates successfully and logs both addresses (no broadcast yet). `MERKLE_ROOT` must be set in `.env` (use the root from Task 6).

- [ ] **Step 3: Commit**

```bash
git add script/Deploy.s.sol
git commit -m "feat: deploy script wiring token, airdrop, and funding"
```

---

## Task 8: Deploy to Sepolia and verify on Etherscan

**Files:** none (produces on-chain artifacts + records addresses)

- [ ] **Step 1: Import a deployer key into Foundry's keystore (no raw keys on disk)**

```bash
cast wallet import deployer --interactive
```
Paste the private key of a throwaway dev address that holds Sepolia ETH. Confirm: `cast wallet address --account deployer`.

- [ ] **Step 2: Broadcast + verify**

```bash
source .env
forge script script/Deploy.s.sol:Deploy \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --account deployer \
  --broadcast --verify \
  --etherscan-api-key "$ETHERSCAN_API_KEY"
```
Expected: two contracts deployed; Etherscan verification reports "Pass - Verified" for both. Copy the two addresses from the log.

- [ ] **Step 3: Confirm a real claim works on-chain**

Using a proof from `tree.json` for one recipient you control:
```bash
cast send <AIRDROP_ADDRESS> \
  "claim(address,uint256,bytes32[])" \
  <RECIPIENT> <AMOUNT_WEI> "[<PROOF_0>,<PROOF_1>...]" \
  --rpc-url "$SEPOLIA_RPC_URL" --account deployer
```
Then check the recipient balance:
```bash
cast call <TOKEN_ADDRESS> "balanceOf(address)(uint256)" <RECIPIENT> --rpc-url "$SEPOLIA_RPC_URL"
```
Expected: balance equals the claimed amount.

- [ ] **Step 4: Record addresses in a deployments file and commit**

Create `deployments/sepolia.json`:
```json
{
  "chainId": 11155111,
  "ProofToken": "0x...",
  "MerkleAirdrop": "0x...",
  "verified": true
}
```
```bash
git add deployments/sepolia.json
git commit -m "chore: record verified Sepolia deployment addresses"
```

---

## Task 9: README (the part recruiters actually read)

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write `README.md`** (fill the `0x…` from Task 8)

```markdown
# Proof Token + Merkle Airdrop

![Solidity](https://img.shields.io/badge/Solidity-363636?style=for-the-badge&logo=solidity&logoColor=white)
![Foundry](https://img.shields.io/badge/Foundry-2A2A2A?style=for-the-badge)
![Tested](https://img.shields.io/badge/tests-passing-3FB950?style=for-the-badge)

A fixed-supply ERC-20 and a Merkle-proof airdrop distributor — built with Foundry,
fully tested (unit + fuzz), and **deployed and verified on Sepolia.**

## Verified on Sepolia

| Contract | Address |
|----------|---------|
| ProofToken (PROOF) | [`0x...`](https://sepolia.etherscan.io/address/0x...#code) |
| MerkleAirdrop | [`0x...`](https://sepolia.etherscan.io/address/0x...#code) |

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
forge test -vvv          # unit + revert tests
forge test --fuzz-runs 5000   # fuzz the single-claim invariant
```

## Generate proofs

```bash
cd script/merkle && npm install
node generate.mjs        # edit the recipients array first
```

## Design notes

- **CEI ordering** in `claim` (mark-claimed before transfer) plus `SafeERC20` —
  reentrancy- and weird-token-safe without a reentrancy guard.
- **Immutable** `token` and `merkleRoot` — no admin can change eligibility post-deploy.
- **Custom errors** over `require` strings for gas + typed test assertions.
- Leaf hashing (`keccak256(bytes.concat(keccak256(abi.encode(account, amount))))`)
  is byte-compatible with OpenZeppelin's `@openzeppelin/merkle-tree`.

### What I'd add for production
A claim **deadline** + owner `sweep()` of unclaimed tokens, and a bitmap
(`claimedBitMap`) keyed by leaf index instead of an `address => bool` mapping to
cut per-claim gas. Left out here to keep the proof surface minimal.

## License

MIT
```

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "docs: README with verified addresses and design notes"
```

---

## Task 10: CI — run the test suite on every push

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: Write the workflow** (`.github/workflows/ci.yml`)

```yaml
name: ci
on:
  push:
  pull_request:
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          submodules: recursive
      - uses: foundry-rs/foundry-toolchain@v1
      - run: forge build --sizes
      - run: forge test -vvv
```

- [ ] **Step 2: Commit, create the GitHub repo, push**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: run forge build + tests on push"
gh repo create pooriazln/evm-token-airdrop --public --source=. --remote=origin --push
```
Then set the remote to SSH (project convention):
```bash
git remote set-url origin git@github.com:pooriazln/evm-token-airdrop.git
```
Expected: green CI check on the new repo; pin it on your profile.

---

## Self-Review (completed by plan author)

- **Spec coverage:** ERC-20 (Task 2), Merkle airdrop (Tasks 3–5), off-chain proofs (Task 6), deploy (Task 7), testnet verify (Task 8), README with address (Task 9), CI (Task 10). ✓
- **Placeholder scan:** No TBD/TODO; every code step contains complete, runnable code. The only intentional fill-ins are the `0x…` deployed addresses (unknowable until Task 8) and the recipient list in `generate.mjs`. ✓
- **Type consistency:** `claim(address,uint256,bytes32[])`, `hasClaimed`, errors `AlreadyClaimed`/`InvalidProof`, and the leaf-hash expression are identical across contract, tests, deploy `cast send`, and README. ✓

---

## How to execute this in a fresh session

1. Open a new Claude Code session in `/home/pooria/projects/evm-token-airdrop`.
2. Point it at this file: *"Execute PLAN.md task by task."*
3. It should use **superpowers:subagent-driven-development** (fresh subagent per task, review between) or **superpowers:executing-plans** (inline with checkpoints).
4. Tasks 1–7, 9, 10 need no network. Task 8 needs the RPC URL, Etherscan key, and Sepolia ETH from the Prerequisites.
