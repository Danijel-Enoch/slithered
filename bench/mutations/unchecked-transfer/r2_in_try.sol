pragma solidity 0.8.20;
interface IERC20 { function transfer(address to, uint256 a) external returns (bool); }
contract C {
    IERC20 public token;
    function pay(address to, uint256 a) external {
        try token.transfer(to, a) returns (bool ok) {
        } catch {
            revert("failed");
        }
    }
}
