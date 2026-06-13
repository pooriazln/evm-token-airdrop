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

    /// @notice Claims `amount` tokens for `account` if `proof` is valid against the
    ///         Merkle root and `account` has not already claimed.
    /// @dev Permissionless: anyone may submit a valid proof on behalf of `account`;
    ///      tokens are always sent to `account`. This mirrors the canonical
    ///      Uniswap-style distributor and enables relayed/gasless claims.
    /// @param account The eligible recipient (also the leaf key).
    /// @param amount  The exact allocation encoded in the leaf.
    /// @param proof   Merkle proof for (account, amount) against `merkleRoot`.
    function claim(address account, uint256 amount, bytes32[] calldata proof) external {
        if (hasClaimed[account]) revert AlreadyClaimed();

        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(account, amount))));
        if (!MerkleProof.verifyCalldata(proof, merkleRoot, leaf)) revert InvalidProof();

        // Effects before interaction (CEI) — guards against reentrancy.
        hasClaimed[account] = true;
        token.safeTransfer(account, amount);

        emit Claimed(account, amount);
    }
}
