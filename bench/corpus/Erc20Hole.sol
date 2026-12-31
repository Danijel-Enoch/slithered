// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

contract Erc20Hole {
    IERC20 public token;

    constructor(IERC20 token_) {
        token = token_;
    }

    function payout(address to, uint256 amount) external {
        token.transfer(to, amount);
    }

    function pull(address from, uint256 amount) external {
        token.transferFrom(from, address(this), amount);
    }
}
