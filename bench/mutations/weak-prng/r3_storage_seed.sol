pragma solidity 0.8.20;
contract C {
    uint256 private seed;
    function reseed() external { seed = block.prevrandao; }
    function roll() external view returns (uint256) { return seed % 6; }
}
