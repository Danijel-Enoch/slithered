// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract LowLevel {
    address public implementation;

    function ping(address target) external {
        target.call(abi.encodeWithSignature("ping()"));
    }

    function pay(address payable who, uint256 amount) external {
        who.send(amount);
    }

    function forward(address target, bytes calldata data) external {
        (bool ok, ) = target.delegatecall(data);
        require(ok, "delegatecall");
    }

    function upgrade(address next) external {
        implementation = next;
    }
}
