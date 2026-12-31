// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract TokenHole {
    mapping(address => uint256) public balances;

    function airdrop() public {
        balances[msg.sender] = 1000;
    }

    function consume() public {
        require(balances[msg.sender] > 0);
        balances[msg.sender] -= 1;
    }

    function backdoor(uint256 amount) public {
        balances[msg.sender] += amount;
    }

    function echidna_balance_under_1000() public view returns (bool) {
        return balances[msg.sender] <= 1000;
    }
}
