pragma solidity 0.8.20;
contract C {
    function roll() external view returns (uint256) {
        uint256 seed = block.timestamp;
        return uint256(keccak256(abi.encodePacked(seed))) % 6;
    }
}
