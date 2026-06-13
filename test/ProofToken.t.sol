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
