// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Suicidal {
    address public owner;

    constructor() {
        owner = msg.sender;
    }

    function kill() external {
        selfdestruct(payable(msg.sender));
    }

    function rescue(address payable to, uint256 amount) external {
        to.transfer(amount);
    }

    function safeKill() external {
        require(msg.sender == owner, "auth");
        selfdestruct(payable(owner));
    }
}
