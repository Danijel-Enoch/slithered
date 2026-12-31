// SPDX-License-Identifier: MIT
pragma solidity ^0.7.6;

contract bank {
    mapping(address => uint256) public balances;
    address public owner;
    uint256 private neverRead;
    uint256 public rate = 7;

    event Deposited(address indexed who, uint256 amount);

    constructor() {
        owner = msg.sender;
    }

    function deposit() public payable {
        balances[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    function withdraw(uint256 amount) public {
        require(balances[msg.sender] >= amount);
        (bool ok, ) = msg.sender.call{value: amount}("");
        balances[msg.sender] -= amount;
    }

    function setOwner(address newOwner) public {
        owner = newOwner;
    }

    function Kill() public {
        selfdestruct(payable(msg.sender));
    }

    function login() public view returns (bool) {
        return tx.origin == owner;
    }

    function lucky(uint256 n) public view returns (uint256) {
        return uint256(keccak256(abi.encodePacked(block.timestamp, n))) % 100;
    }

    function share(uint256 amount) public view returns (uint256) {
        return amount / rate * 100;
    }

    function payEveryone(address payable[] memory who) public {
        for (uint256 i = 0; i < who.length; i++) {
            who[i].transfer(1 ether);
        }
    }
}
