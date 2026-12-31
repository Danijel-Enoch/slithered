// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Counter {
    uint256 public counter;
    bool private tripped;

    function bump() public {
        counter += 1;
        if (counter == 17) {
            tripped = true;
        }
    }

    function reset() public {
        counter = 0;
    }

    function echidna_never_tripped() public view returns (bool) {
        return !tripped;
    }
}
