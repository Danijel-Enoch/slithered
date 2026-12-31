pragma solidity 0.8.20;
contract C {
    address public owner;
    constructor() { owner = msg.sender; }
    modifier onlyOwner() { require(msg.sender == owner, "auth"); _; }
    function setOwner(address n) external onlyOwner { owner = n; }
}
