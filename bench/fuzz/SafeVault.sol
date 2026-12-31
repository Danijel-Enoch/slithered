// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract SafeVault {
    mapping(address => uint256) public shares;
    uint256 public totalShares;

    function mint(uint256 amount) public {
        require(amount < 1e30, "too big");
        shares[msg.sender] += amount;
        totalShares += amount;
    }

    function burn(uint256 amount) public {
        require(shares[msg.sender] >= amount, "balance");
        shares[msg.sender] -= amount;
        totalShares -= amount;
    }

    function echidna_shares_never_exceed_total() public view returns (bool) {
        return shares[msg.sender] <= totalShares;
    }
}
