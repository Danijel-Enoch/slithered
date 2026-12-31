pragma solidity 0.8.20;
contract C {
    address public treasury;
    function setTreasury(address n, bool apply) external {
        if (apply) { treasury = n; }
    }
}
