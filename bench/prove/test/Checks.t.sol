// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

contract ChecksTest {
    uint256 public total = 10;

    /// A single magic value no random fuzzer would guess.
    function check_never_42(uint256 x) public pure {
        assert(x != 42);
    }

    /// The magic value sits behind two assumptions.
    function check_window(uint256 x) public pure {
        require(x > 100);
        require(x < 200);
        assert(x != 150);
    }

    /// True for every input: should report no counterexample.
    function check_increment_grows(uint256 a) public pure {
        require(a < 1000);
        assert(a + 1 > a);
    }

    /// Reachable only by draining the whole balance.
    function check_cannot_empty(uint256 amount) public {
        require(amount <= total);
        total = total - amount;
        assert(total > 0);
    }

    /// Wrapping only shows up without the 0.8 checks.
    function check_no_overflow(uint256 x, uint256 y) public pure {
        unchecked {
            assert(x + y >= x);
        }
    }

    /// Two inputs must line up exactly.
    function check_pair(uint256 a, uint256 b) public pure {
        require(a < 1000);
        require(b < 1000);
        assert(a + b != 1500);
    }
}
