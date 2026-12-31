pragma solidity 0.8.20;
contract C {
    address public owner;
    function _set(address n) internal { owner = n; }
    function setOwner(address n) external { _set(n); }
}
