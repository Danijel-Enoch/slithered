pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public credit;
    function creditAll(address[] calldata who) external payable {
        uint256 each = msg.value / who.length;
        for (uint256 i = 0; i < who.length; i++) { credit[who[i]] += each; }
    }
}
