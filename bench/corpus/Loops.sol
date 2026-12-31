// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Loops {
    mapping(address => uint256) public shares;
    uint256 public counted;

    function payMany(address payable[] calldata who) external {
        for (uint256 i = 0; i < who.length; i++) {
            who[i].transfer(1 ether);
        }
    }

    function creditMany(address[] calldata who) external payable {
        for (uint256 i = 0; i < who.length; i++) {
            shares[who[i]] += msg.value;
            counted += 1;
        }
    }
}
