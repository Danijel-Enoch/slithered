pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public bal;
    function withdraw(uint256 amt) external {
        require(bal[msg.sender] >= amt);
        (bool ok, ) = msg.sender.call{value: amt}("");
        require(ok);
        bal[msg.sender] -= amt;
    }
}
