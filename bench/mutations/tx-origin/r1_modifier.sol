pragma solidity 0.8.20;
contract C {
    address public owner;
    modifier auth() { require(tx.origin == owner, "no"); _; }
    function setOwner(address n) external auth { owner = n; }
}
