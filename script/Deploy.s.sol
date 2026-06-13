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
