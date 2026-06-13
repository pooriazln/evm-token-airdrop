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
        assertTrue(airdrop.hasClaimed(bob));
    }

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
}
