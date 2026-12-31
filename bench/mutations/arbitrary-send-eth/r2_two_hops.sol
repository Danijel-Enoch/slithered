pragma solidity 0.8.20;
contract C {
    function pay(address payable to, uint256 amt) external {
        address payable a = to;
        address payable b = a;
        b.transfer(amt);
    }
}
