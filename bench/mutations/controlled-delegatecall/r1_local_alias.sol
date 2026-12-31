pragma solidity 0.8.20;
contract C {
    function run(address target, bytes calldata d) external {
        address t = target;
        (bool ok, ) = t.delegatecall(d);
        require(ok);
    }
}
