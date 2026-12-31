pragma solidity 0.8.20;
contract C {
    function roll() external view returns (uint256) {
        return uint256(blockhash(block.number - 1)) % 6;
    }
}
