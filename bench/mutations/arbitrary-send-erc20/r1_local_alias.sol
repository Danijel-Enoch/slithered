pragma solidity 0.8.20;
interface IERC20 { function transferFrom(address f, address t, uint256 a) external returns (bool); }
contract C {
    IERC20 public token;
    function pull(address from, uint256 a) external {
        address victim = from;
        bool ok = token.transferFrom(victim, address(this), a);
        require(ok);
    }
}
