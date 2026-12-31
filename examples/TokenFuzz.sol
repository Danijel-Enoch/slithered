// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// A token with a deliberate hole, for `slithered fuzz`.
contract Token {
    mapping(address => uint256) public balances;
    uint256 public totalSupply;

    function airdrop() public {
        balances[msg.sender] = 1000;
        totalSupply = 1000;
    }

    function transfer(address to, uint256 amount) public {
        require(balances[msg.sender] >= amount, "balance");
        balances[msg.sender] -= amount;
        balances[to] += amount;
    }

    function backdoor(uint256 amount) public {
        balances[msg.sender] += amount;
    }

    function echidna_balance_under_1000() public view returns (bool) {
        return balances[msg.sender] <= 1000;
    }
}
