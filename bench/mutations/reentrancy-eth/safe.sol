pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public bal;
    function withdraw() external {
        uint256 amt = bal[msg.sender];
        bal[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: amt}("");
        require(ok);
    }
}
