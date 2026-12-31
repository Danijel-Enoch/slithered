pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public bal;
    function _send(address to, uint256 amt) internal {
        (bool ok, ) = to.call{value: amt}("");
        require(ok);
    }
    function withdraw() external {
        uint256 amt = bal[msg.sender];
        _send(msg.sender, amt);
        bal[msg.sender] = 0;
    }
}
