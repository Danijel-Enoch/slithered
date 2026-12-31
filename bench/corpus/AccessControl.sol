// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract AccessControl {
    address public owner;
    address public treasury;
    uint256 public fee;
    bool public paused;

    constructor() {
        owner = msg.sender;
    }

    function setOwner(address newOwner) external {
        owner = newOwner;
    }

    function setTreasury(address newTreasury) external {
        require(msg.sender == owner, "auth");
        treasury = newTreasury;
    }

    function setFee(uint256 newFee) external {
        require(tx.origin == owner, "auth");
        fee = newFee;
    }

    function pause() external {
        paused = true;
    }
}
