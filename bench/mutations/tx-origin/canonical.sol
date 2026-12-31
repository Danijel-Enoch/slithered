pragma solidity 0.8.20;
contract C {
    address public owner;
    function setOwner(address n) external { require(tx.origin == owner); owner = n; }
}
