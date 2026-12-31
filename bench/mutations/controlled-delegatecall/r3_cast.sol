pragma solidity 0.8.20;
contract C {
    function run(address target, bytes calldata d) external {
        (bool ok, ) = address(uint160(target)).delegatecall(d);
        require(ok);
    }
}
