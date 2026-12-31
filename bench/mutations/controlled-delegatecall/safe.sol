pragma solidity 0.8.20;
contract C {
    address public immutable impl;
    constructor(address a) { impl = a; }
    function run(bytes calldata d) external {
        (bool ok, ) = impl.delegatecall(d);
        require(ok);
    }
}
