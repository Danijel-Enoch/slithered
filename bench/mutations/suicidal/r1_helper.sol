pragma solidity 0.8.20;
contract C {
    function _die() internal { selfdestruct(payable(msg.sender)); }
    function kill() external { _die(); }
}
