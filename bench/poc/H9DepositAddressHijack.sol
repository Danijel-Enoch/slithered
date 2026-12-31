// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

/// Minimal reproduction of the confirmed High in audit-comp-polyester
/// (`ZipperFactoryKey`, recorded as H9 in its audit-notes/11-findings.md).
///
/// Deposit-address links live in two tiers: a per-chain map and a per-address-family map.
/// The resolver reads the family tier first and falls back to the chain tier, but the family
/// registration path only checks the tier it writes to. Once a chain joins an address family
/// after chain-level links already exist, the same address can be registered a second time to
/// a different account, and the family entry wins.
///
/// The deposit address is modelled as a uint256 rather than `bytes`: the bug is about which
/// map is consulted, not about address encoding.
contract H9DepositAddressHijack {
    // chainId => depositAddress => account
    mapping(uint16 => mapping(uint256 => address)) public depositAddressToAccount;
    // familyId => depositAddress => account
    mapping(uint16 => mapping(uint256 => address)) public familyDepositAddressToAccount;
    // familyId => account => depositAddress
    mapping(uint16 => mapping(address => uint256)) public accountToFamilyDepositAddress;
    // chainId => familyId (0 means the chain is not in a family)
    mapping(uint16 => uint16) public addressFamilyIds;

    /// The resolver: family tier first, chain tier as a fallback.
    function activeLink(uint16 chainId, uint256 depositAddress) public view returns (address) {
        uint16 familyId = addressFamilyIds[chainId];
        if (familyId == 0) {
            return depositAddressToAccount[chainId][depositAddress];
        }
        address account = familyDepositAddressToAccount[familyId][depositAddress];
        if (account != address(0)) {
            return account;
        }
        return depositAddressToAccount[chainId][depositAddress];
    }

    function createDepositAddress(uint16 chainId, address account, uint256 depositAddress) public {
        uint16 familyId = addressFamilyIds[chainId];
        if (familyId == 0) {
            // Chain tier: checks the chain tier, which is the only one that exists yet.
            require(depositAddressToAccount[chainId][depositAddress] == address(0), "taken");
            depositAddressToAccount[chainId][depositAddress] = account;
        } else {
            // Family tier: checks only the family tier. The chain-tier entry is not consulted.
            require(familyDepositAddressToAccount[familyId][depositAddress] == address(0), "taken");
            accountToFamilyDepositAddress[familyId][account] = depositAddress;
            familyDepositAddressToAccount[familyId][depositAddress] = account;
        }
    }

    function joinAddressFamily(uint16 chainId, uint16 familyId) public {
        addressFamilyIds[chainId] = familyId;
    }

    // ---------------------------------------------------------------- the property

    /// The invariant the protocol relies on: an address resolves to the account that
    /// registered it, and nobody else can take it.
    function check_depositAddressCannotBeHijacked(
        uint16 chainId,
        uint16 familyId,
        uint256 depositAddress,
        address alice,
        address mallory
    ) public {
        require(chainId != 0);
        require(familyId != 0);
        require(alice != address(0));
        require(mallory != address(0));
        require(alice != mallory);

        // 1. Alice registers while the chain has no address family.
        addressFamilyIds[chainId] = 0;
        createDepositAddress(chainId, alice, depositAddress);
        assert(activeLink(chainId, depositAddress) == alice);

        // 2. The chain later joins an address family.
        joinAddressFamily(chainId, familyId);

        // 3. Mallory registers the very same deposit address.
        createDepositAddress(chainId, mallory, depositAddress);

        // 4. It must still resolve to Alice.
        assert(activeLink(chainId, depositAddress) == alice);
    }

    /// The same hijack must also be impossible when the family already exists first, which is
    /// the ordering the protocol does handle. This one is expected to hold.
    function check_familyFirstIsSafe(
        uint16 chainId,
        uint16 familyId,
        uint256 depositAddress,
        address alice,
        address mallory
    ) public {
        require(chainId != 0);
        require(familyId != 0);
        require(alice != address(0));
        require(mallory != address(0));
        require(alice != mallory);

        addressFamilyIds[chainId] = familyId;
        createDepositAddress(chainId, alice, depositAddress);
        createDepositAddress(chainId, mallory, depositAddress);

        assert(activeLink(chainId, depositAddress) == alice);
    }
}
