// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// Cases a linear solver cannot reason about, where an SMT solver can.
contract HardTest {
    /// Needs factoring 391 = 17 * 23.
    function check_product(uint256 x, uint256 y) public pure {
        require(x > 1 && x < 100);
        require(y > 1 && y < 100);
        assert(x * y != 391);
    }

    /// Needs bit-level reasoning.
    function check_mask(uint256 x) public pure {
        assert(x & 0xff != 0x42);
    }

    /// Needs a hash preimage, which halmos models as an uninterpreted function.
    function check_hash(uint256 x) public pure {
        assert(uint256(keccak256(abi.encodePacked(x))) % 1000 != 7);
    }

    /// A loop whose trip count is symbolic.
    function check_loop(uint256 n) public pure {
        require(n <= 10);
        uint256 acc = 0;
        for (uint256 i = 0; i < n; i++) {
            acc += 2;
        }
        assert(acc != 14);
    }

    /// Two assumptions that cannot both hold: no counterexample exists.
    function check_contradiction(uint256 x) public pure {
        require(x > 100);
        require(x < 50);
        assert(false);
    }
}
