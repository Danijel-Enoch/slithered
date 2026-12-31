// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// The source the bytecode fixture was compiled from, kept so the bytecode run can be
/// compared against a source run of the same contract.
contract Vault {
    mapping(address => uint256) public balances;
    address public owner;

    function deposit() external payable {
        balances[msg.sender] += msg.value;
    }

    function withdraw(uint256 amount) external {
        require(amount <= balances[msg.sender], "too much");
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok);
        balances[msg.sender] -= amount;
    }

    function setOwner(address n) external {
        owner = n;
    }
}
