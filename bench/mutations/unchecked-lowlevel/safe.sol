pragma solidity 0.8.20;
contract C {
    function ping(address t) external {
        (bool ok, ) = t.call("");
        require(ok, "call failed");
    }
}
