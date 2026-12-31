pragma solidity 0.8.20;
interface IERC20 { function transferFrom(address f, address t, uint256 a) external returns (bool); }
contract C {
    IERC20 public token;
    function _pull(address from, uint256 a) internal {
        bool ok = token.transferFrom(from, address(this), a);
        require(ok);
    }
    function pull(address from, uint256 a) external { _pull(from, a); }
}
