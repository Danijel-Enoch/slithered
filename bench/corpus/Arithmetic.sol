// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Arithmetic {
    uint256 public constant RATE = 7;
    uint256 public pool;

    function share(uint256 amount) external pure returns (uint256) {
        return amount / RATE * 100;
    }

    function unsafeAdd(uint256 a, uint256 b) external pure returns (uint256) {
        unchecked {
            return a + b;
        }
    }

    function drain(uint256 amount) external {
        pool = pool - amount;
    }

    function balanceIsExactly(uint256 target) external view returns (bool) {
        return address(this).balance == target;
    }
}
