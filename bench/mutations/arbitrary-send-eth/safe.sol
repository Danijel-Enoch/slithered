pragma solidity 0.8.20;
contract C {
    address public owner;
    constructor() { owner = msg.sender; }
    function pay(address payable to, uint256 amt) external {
        require(msg.sender == owner, "auth");
        address payable dest = to;
        dest.transfer(amt);
    }
}
