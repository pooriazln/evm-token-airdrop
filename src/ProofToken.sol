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
