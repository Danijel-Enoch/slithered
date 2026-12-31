pragma solidity 0.8.20;
contract C {
    mapping(address => uint256) public credit;
    function creditAll(address[] calldata who) external payable {
        for (uint256 i = 0; i < who.length; i++) {
            if (who[i] != address(0)) { credit[who[i]] += msg.value; }
        }
    }
}
