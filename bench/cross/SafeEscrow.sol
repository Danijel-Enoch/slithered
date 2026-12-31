// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// The control: a two-contract system whose cross-contract invariant actually holds. A tool that
/// reports this is reporting noise.
contract Token {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function approve(address spender, uint256 amount) public returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function mint(address to, uint256 amount) public {
        if (amount > 1e24) return;
        balanceOf[to] += amount;
    }

    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        if (balanceOf[from] < amount || allowance[from][msg.sender] < amount) {
            return false;
        }
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transfer(address to, uint256 amount) public returns (bool) {
        if (balanceOf[msg.sender] < amount) {
            return false;
        }
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract Escrow {
    Token public token;
    uint256 public held;
    mapping(address => uint256) public claims;

    constructor(Token t) {
        token = t;
    }

    /// Checked transfer, and the accounting only moves if the token says it did. The caller must
    /// have approved the escrow first, so no third party can move the escrow's balance.
    function fund(uint256 amount) public {
        require(token.transferFrom(msg.sender, address(this), amount), "transfer failed");
        claims[msg.sender] += amount;
        held += amount;
    }

    /// State before the call, and the amount is bounded by the caller's own claim.
    function release(uint256 amount) public {
        require(claims[msg.sender] >= amount, "claim");
        claims[msg.sender] -= amount;
        held -= amount;
        require(token.transfer(msg.sender, amount), "transfer failed");
    }
}

contract Harness {
    Token public token;
    Escrow public escrow;

    constructor() {
        token = new Token();
        escrow = new Escrow(token);
    }

    function echidna_escrow_is_solvent() public view returns (bool) {
        return token.balanceOf(address(escrow)) >= escrow.held();
    }
}
