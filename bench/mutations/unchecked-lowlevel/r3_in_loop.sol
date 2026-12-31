pragma solidity 0.8.20;
contract C {
    function pingAll(address[] calldata ts) external {
        for (uint256 i = 0; i < ts.length; i++) { ts[i].call(""); }
    }
}
