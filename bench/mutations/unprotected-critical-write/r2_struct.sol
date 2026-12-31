pragma solidity 0.8.20;
contract C {
    struct Config { address admin; }
    Config public config;
    function setAdmin(address n) external { config.admin = n; }
}
