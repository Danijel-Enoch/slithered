pragma solidity 0.8.20;
contract C {
    address public owner;
    constructor() { owner = msg.sender; }
    function kill() external { require(msg.sender == owner, "auth"); selfdestruct(payable(owner)); }
}
