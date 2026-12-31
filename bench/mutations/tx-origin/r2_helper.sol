pragma solidity 0.8.20;
contract C {
    address public owner;
    function _check() internal view returns (bool) { return tx.origin == owner; }
    function setOwner(address n) external { require(_check(), "no"); owner = n; }
}
