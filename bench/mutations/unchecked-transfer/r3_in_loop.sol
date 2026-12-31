pragma solidity 0.8.20;
interface IERC20 { function transfer(address to, uint256 a) external returns (bool); }
contract C {
    IERC20 public token;
    function payMany(address[] calldata to, uint256 a) external {
        for (uint256 i = 0; i < to.length; i++) {
            token.transfer(to[i], a);
        }
    }
}
