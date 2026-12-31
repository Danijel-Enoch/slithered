pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public credit;
    function _credit(address a) internal { credit[a] += msg.value; }
    function creditAll(address[] calldata who) external payable {
        for (uint256 i = 0; i < who.length; i++) { _credit(who[i]); }
    }
}
