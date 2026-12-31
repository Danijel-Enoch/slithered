pragma solidity 0.8.20;
interface IERC20 { function transferFrom(address f, address t, uint256 a) external returns (bool); }
contract C {
    IERC20 public token;
    function steal(address from, address to, uint256 a) external {
        bool ok = token.transferFrom(from, to, a);
        require(ok);
    }
}
