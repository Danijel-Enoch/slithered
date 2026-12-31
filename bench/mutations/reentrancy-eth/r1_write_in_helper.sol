pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public bal;
    function _zero(address a) internal { bal[a] = 0; }
    function withdraw() external {
        uint256 amt = bal[msg.sender];
        (bool ok, ) = msg.sender.call{value: amt}("");
        require(ok);
        _zero(msg.sender);
    }
}
