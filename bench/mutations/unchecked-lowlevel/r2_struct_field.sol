pragma solidity 0.8.20;
contract C {
    struct R { bool ok; }
    R public last;
    function ping(address t) external { (last.ok, ) = t.call(""); }
}
