// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Locked {
    mapping(address => uint256) public credited;

    function fund() external payable {
        credited[msg.sender] += msg.value;
    }

    receive() external payable {}

    function creditOf(address who) external view returns (uint256) {
        return credited[who];
    }
}
