pragma solidity 0.8.20;
contract C {
    address public owner;
    function setOwner(address n) external {
        address caller = tx.origin;
        require(caller == owner);
        owner = n;
    }
}
