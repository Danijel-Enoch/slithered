// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract StateHygiene {
    address public owner;
    uint256 private neverRead;
    uint256 public rate = 7;
    uint256 public cap;

    constructor(uint256 cap_) {
        owner = msg.sender;
        cap = cap_;
    }

    function spend(uint256 rate_) external view returns (uint256) {
        uint256 owner = rate_;
        return owner + cap;
    }

    function uninitialized() external view returns (uint256) {
        return neverRead;
    }
}
