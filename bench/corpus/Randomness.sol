// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Randomness {
    uint256 public lastRoll;
    uint256 public deadline;

    function roll() external returns (uint256) {
        lastRoll = uint256(keccak256(abi.encodePacked(block.timestamp, block.prevrandao, msg.sender))) % 6;
        return lastRoll;
    }

    function weak() external view returns (uint256) {
        return block.number % 100;
    }

    function expired() external view returns (bool) {
        return block.timestamp > deadline;
    }

    function setDeadline(uint256 when) external {
        deadline = when;
    }
}
