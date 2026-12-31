// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// Reentrancy that needs an attacker contract to express. The vault is only wrong when some
/// *other* contract takes control during the transfer, so no single-contract harness can
/// falsify this invariant.
contract Vault {
    mapping(address => uint256) public balances;

    function deposit() external payable {
        balances[msg.sender] += msg.value;
    }

    /// The bug: the balance is zeroed *after* the call, so a receiver that calls back in sees
    /// its old balance and is paid twice — out of someone else's deposit.
    function withdraw() external {
        uint256 amount = balances[msg.sender];
        if (amount == 0) {
            return;
        }
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "send failed");
        balances[msg.sender] = 0;
    }
}

contract Attacker {
    Vault public vault;
    uint256 public hits;

    constructor(Vault v) {
        vault = v;
    }

    function attack() external payable {
        vault.deposit{value: msg.value}();
        vault.withdraw();
    }

    receive() external payable {
        if (hits < 1) {
            hits += 1;
            vault.withdraw();
        }
    }
}

/// The harness is the victim: it deposits, and then must still be able to get its money back.
contract Harness {
    Vault public vault;
    Attacker public bob;

    constructor() {
        vault = new Vault();
        bob = new Attacker(vault);
    }

    function victimDeposits() external payable {
        vault.deposit{value: msg.value}();
    }

    function bobAttacks() external payable {
        bob.attack{value: msg.value}();
    }

    /// Whatever else happens, the vault must still hold what it owes the victim.
    function echidna_victim_is_still_payable() public view returns (bool) {
        return address(vault).balance >= vault.balances(address(this));
    }
}
