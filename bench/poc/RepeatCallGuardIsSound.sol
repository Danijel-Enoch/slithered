// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

/// slithered reported `incorrect-equality` on audit-comp-polyester's `RepeatCallGuard`:
///   `_lastCallTxs[msg.sender] == block.number`
/// The rule fires because the compared value is block-derived. This PoC asks whether that
/// matters: does the guard still do its job?
contract RepeatCallGuardIsSound {
    mapping(address => uint256) internal _lastCallTxs;
    mapping(address => bool) internal _allowRepeatCall;
    uint256 public calls;

    function allowRepeat(address who, bool allow) public {
        _allowRepeatCall[who] = allow;
    }

    /// The modifier's body, inlined so it can be reasoned about directly.
    function guardedCall(address caller, uint256 blockNumber) public returns (bool) {
        if (!_allowRepeatCall[caller] && _lastCallTxs[caller] == blockNumber) {
            return false;
        }
        _lastCallTxs[caller] = blockNumber;
        calls += 1;
        return true;
    }

    // ---------------------------------------------------------------- the property

    /// Two calls from the same sender in the same block: the second must be refused.
    function check_secondCallInSameBlockIsRefused(address caller, uint256 blockNumber) public {
        require(caller != address(0));
        require(blockNumber > 0);
        require(_lastCallTxs[caller] == 0);
        require(!_allowRepeatCall[caller]);

        bool first = guardedCall(caller, blockNumber);
        assert(first);
        bool second = guardedCall(caller, blockNumber);
        assert(!second);
    }

    /// A later block must be allowed through, or the guard would be a permanent lock.
    function check_nextBlockIsAllowed(address caller, uint256 firstBlock, uint256 laterBlock) public {
        require(caller != address(0));
        require(firstBlock > 0);
        require(laterBlock > firstBlock);
        require(_lastCallTxs[caller] == 0);
        require(!_allowRepeatCall[caller]);

        assert(guardedCall(caller, firstBlock));
        assert(guardedCall(caller, laterBlock));
    }

    /// The escape hatch must work when it is set.
    function check_allowRepeatLetsTheSecondCallThrough(address caller, uint256 blockNumber) public {
        require(caller != address(0));
        require(blockNumber > 0);
        require(_lastCallTxs[caller] == 0);

        allowRepeat(caller, true);
        assert(guardedCall(caller, blockNumber));
        assert(guardedCall(caller, blockNumber));
    }
}
