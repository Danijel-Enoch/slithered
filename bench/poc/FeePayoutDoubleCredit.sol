// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

/// Distilled from audit-comp-polyester `ZipperFactoryFee`, where slithered reported
/// `reentrancy-cross-function` on `settleWithdrawFee` / `sweepFailedWithdrawFee`.
///
/// Both read `withdrawFees[requestId]`, and both credit `failedPayoutBalances[feeToken]` when
/// the payout transfer fails — without clearing the fee's LOCKED status on the failure path.
/// So the question is not re-entrancy: it is whether the same fee can be credited to the
/// pending-payout pool twice by failing the transfer twice.
contract FeePayoutDoubleCredit {
    uint8 constant FEE_STATUS_NONE = 0;
    uint8 constant FEE_STATUS_LOCKED = 1;
    uint8 constant FEE_STATUS_SETTLED = 2;
    uint8 constant FEE_STATUS_FAILED_SWEEP = 3;

    struct FeeState {
        uint8 status;
        address feeToken;
        address feeRecipient;
        uint256 feeZAmount;
    }

    mapping(uint256 => FeeState) public withdrawFees;
    mapping(address => uint256) public failedPayoutBalances;
    address public failedWithdrawRecovery;
    /// Set to false to model a fee token whose transfer returns false.
    bool public transferSucceeds;

    function lockFee(uint256 requestId, address feeToken, address recipient, uint256 amount) public {
        FeeState storage feeState = withdrawFees[requestId];
        feeState.status = FEE_STATUS_LOCKED;
        feeState.feeToken = feeToken;
        feeState.feeRecipient = recipient;
        feeState.feeZAmount = amount;
    }

    function _tryTransfer(address, address, uint256) internal view returns (bool) {
        return transferSucceeds;
    }

    /// The shape of the real `settleWithdrawFee`.
    function settleWithdrawFee(uint256 requestId) public returns (bool) {
        FeeState storage feeState = withdrawFees[requestId];
        if (feeState.status == FEE_STATUS_LOCKED) {
            address feeToken = feeState.feeToken;
            uint256 feeZAmount = feeState.feeZAmount;
            address feeRecipient = feeState.feeRecipient;
            if (!_tryTransfer(feeToken, feeRecipient, feeZAmount)) {
                failedPayoutBalances[feeToken] += feeZAmount;
                return false;
            }
            feeState.status = FEE_STATUS_SETTLED;
            return true;
        }
        return false;
    }

    /// The shape of the real `sweepFailedWithdrawFee`.
    function sweepFailedWithdrawFee(uint256 requestId) public returns (bool) {
        FeeState storage feeState = withdrawFees[requestId];
        if (feeState.status == FEE_STATUS_LOCKED) {
            address recovery = failedWithdrawRecovery;
            require(recovery != address(0), "recovery");
            address feeToken = feeState.feeToken;
            uint256 feeZAmount = feeState.feeZAmount;
            if (!_tryTransfer(feeToken, recovery, feeZAmount)) {
                failedPayoutBalances[feeToken] += feeZAmount;
                return false;
            }
            feeState.status = FEE_STATUS_FAILED_SWEEP;
            return true;
        }
        return false;
    }

    // ---------------------------------------------------------------- the property

    /// A fee of `amount` must never put more than `amount` into the pending-payout pool,
    /// however many times its payout fails.
    function check_feeCreditedAtMostOnce(
        uint256 requestId,
        address feeToken,
        address recipient,
        uint256 amount
    ) public {
        require(amount > 0);
        require(amount < 1000000);
        require(feeToken != address(0));
        require(recipient != address(0));
        failedWithdrawRecovery = address(0xbeef);
        transferSucceeds = false;
        require(failedPayoutBalances[feeToken] == 0);

        lockFee(requestId, feeToken, recipient, amount);

        // The endpoint tries to pay the recipient; the fee token refuses.
        settleWithdrawFee(requestId);
        // The endpoint then sweeps to the recovery address; it refuses again.
        sweepFailedWithdrawFee(requestId);

        assert(failedPayoutBalances[feeToken] <= amount);
    }

    /// When the payout succeeds, the fee must not land in the pending pool at all.
    function check_successfulPayoutCreditsNothing(
        uint256 requestId,
        address feeToken,
        address recipient,
        uint256 amount
    ) public {
        require(amount > 0);
        require(amount < 1000000);
        require(feeToken != address(0));
        require(recipient != address(0));
        transferSucceeds = true;
        require(failedPayoutBalances[feeToken] == 0);

        lockFee(requestId, feeToken, recipient, amount);
        settleWithdrawFee(requestId);
        sweepFailedWithdrawFee(requestId);

        assert(failedPayoutBalances[feeToken] == 0);
    }
}
