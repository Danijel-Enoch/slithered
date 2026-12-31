pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public credit;
    function creditAll(address[] calldata who) external payable {
        uint256 i = 0;
        while (i < who.length) { credit[who[i]] += msg.value; i++; }
    }
}
