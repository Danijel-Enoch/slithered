// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// The escrow is written correctly, but the token it trusts lets anyone move anyone's balance:
/// `transferFrom` has no allowance check. The escrow's solvency is therefore broken by a call to
/// a contract the escrow never touches, which is as cross-contract as a bug gets.
///
/// This fixture exists because echidna found this bug in what was meant to be the clean control,
/// and finding it needs a 3-call sequence whose middle argument is the escrow's own address.
contract Token {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) public {
        if (amount > 1e24) return;
        balanceOf[to] += amount;
    }

    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        if (balanceOf[from] < amount) {
            return false;
        }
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

    /// Checked transfer, and the accounting only moves if the token says it did.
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
