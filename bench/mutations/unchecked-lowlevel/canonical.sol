pragma solidity 0.8.20;
contract C { function ping(address t) external { t.call(""); } }
