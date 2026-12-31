pragma solidity 0.8.20;
contract C {
    function kill(bool now_) external {
        if (now_) { selfdestruct(payable(msg.sender)); }
    }
}
