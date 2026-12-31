pragma solidity 0.8.20;
contract C { function kill() external { selfdestruct(payable(msg.sender)); } }
