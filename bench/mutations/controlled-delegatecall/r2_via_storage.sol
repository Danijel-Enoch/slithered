pragma solidity 0.8.20;
contract C {
    address public impl;
    function setImpl(address a) external { impl = a; }
    function run(bytes calldata d) external {
        (bool ok, ) = impl.delegatecall(d);
        require(ok);
    }
}
