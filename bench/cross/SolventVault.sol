// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// A solvency invariant that exists only *between* two contracts: the token's record of what the
/// vault holds must cover the vault's own accounting. Neither contract is wrong on its own.
contract Token {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) public {
        if (amount > 1e24) return;
        balanceOf[to] += amount;
    }

    /// A non-reverting ERC-20: a short balance is reported by the return value, not a revert.
    /// Plenty of real tokens behave this way, which is why ignoring the bool is a bug.
    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        if (balanceOf[from] < amount) {
            return false;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract Vault {
    Token public token;
    uint256 public totalDeposits;
    mapping(address => uint256) public shares;

    constructor(Token t) {
        token = t;
    }

    /// The bug: the return value of `transferFrom` is never checked, so a caller with no tokens
    /// is still credited. Only the token contract knows the transfer did not happen.
    function deposit(uint256 amount) public {
        token.transferFrom(msg.sender, address(this), amount);
        shares[msg.sender] += amount;
        totalDeposits += amount;
    }
}

contract Harness {
    Token public token;
    Vault public vault;

    constructor() {
        token = new Token();
        vault = new Vault(token);
    }

    /// Reads both contracts; unfalsifiable with either one alone.
    function echidna_vault_is_solvent() public view returns (bool) {
        return token.balanceOf(address(vault)) >= vault.totalDeposits();
    }
}
