pragma solidity 0.8.20;
// The block data is read in a helper and only reduced into a range by its caller.
contract C {
    function _seed() private view returns (uint256) {
        return uint256(keccak256(abi.encodePacked(block.timestamp, block.prevrandao)));
    }

    function roll() external view returns (uint256) {
        uint256 drawn = _seed();
        return drawn % 6;
    }
}
