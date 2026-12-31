pragma solidity 0.8.20;
interface IVRF { function randomWord(uint256 id) external view returns (uint256); }
contract C {
    IVRF public vrf;
    function roll(uint256 id) external view returns (uint256) { return vrf.randomWord(id) % 6; }
}
