pragma solidity 0.8.20;
contract C {
    function pay(address to, uint256 amt) external {
        address dest = to;
        (bool ok, ) = dest.call{value: amt}("");
        require(ok);
    }
}
