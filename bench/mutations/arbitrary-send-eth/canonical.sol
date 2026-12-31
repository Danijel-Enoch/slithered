pragma solidity 0.8.20;
contract C {
    function pay(address payable to, uint256 amt) external { to.transfer(amt); }
}
