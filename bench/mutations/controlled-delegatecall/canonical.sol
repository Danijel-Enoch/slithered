pragma solidity 0.8.20;
contract C {
    function run(address target, bytes calldata d) external {
        (bool ok, ) = target.delegatecall(d);
        require(ok);
    }
}
