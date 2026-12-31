// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// Symbolic checks for `slithered prove`, in halmos' `check_` style.
contract Checks {
    uint256 public total = 10;

    function check_never_42(uint256 x) public pure {
        assert(x != 42);
    }

    function check_window(uint256 x) public pure {
        require(x > 100);
        require(x < 200);
        assert(x != 150);
    }

    function check_increment_grows(uint256 a) public pure {
        require(a < 1000);
        assert(a + 1 > a);
    }

    function check_cannot_empty(uint256 amount) public {
        require(amount <= total);
        total = total - amount;
        assert(total > 0);
    }
}
