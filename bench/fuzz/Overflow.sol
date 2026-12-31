// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Overflow {
    uint256 public total;

    function add(uint256 x) public {
        total = total + x;
    }

    function sub(uint256 x) public {
        total = total - x;
    }

    function echidna_total_sane() public view returns (bool) {
        return total < type(uint256).max;
    }
}
