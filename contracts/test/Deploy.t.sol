// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../script/Deploy.s.sol";
import {DescentToken} from "../src/DescentToken.sol";
import {DescentVault} from "../src/DescentVault.sol";

/// The deployment (decision 0046): the treasury lands in the vault and nowhere else, the roles
/// and limits are what was asked, and no chain but a local one and the testnet will take it.
contract DeployTest is Test {
    Deploy internal script;
    address internal admin = makeAddr("admin");
    address internal operator = makeAddr("operator");
    address internal guardian = makeAddr("guardian");

    function setUp() public {
        script = new Deploy();
    }

    function _config() internal view returns (Deploy.Config memory config) {
        config.admin = admin;
        config.operator = operator;
        config.guardian = guardian;
        config.name = "Descent Test Token";
        config.symbol = "tDESCENT";
        config.maxPerRelease = 100_000e18;
        config.dailyReleaseCap = 1_000_000e18;
        config.dailyBurnCap = 1_000_000e18;
    }

    function test_PutsTheTreasuryInTheVaultAndNowhereElse() public {
        (DescentToken token, DescentVault vault) = script.deploy(_config());
        assertEq(token.totalSupply(), 100_000_000e18);
        assertEq(token.balanceOf(address(vault)), 100_000_000e18);
        assertEq(token.balanceOf(admin), 0);
        assertEq(token.balanceOf(address(script)), 0);
        assertEq(script.TREASURY(), token.CAP() / 10);
    }

    function test_HandsOutTheRolesAsAsked() public {
        (DescentToken token, DescentVault vault) = script.deploy(_config());
        assertTrue(token.hasRole(token.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(token.hasRole(token.MINTER_ROLE(), admin));
        assertTrue(vault.hasRole(vault.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(vault.hasRole(vault.OPERATOR_ROLE(), operator));
        assertTrue(vault.hasRole(vault.GUARDIAN_ROLE(), guardian));
        assertFalse(token.hasRole(token.MINTER_ROLE(), operator));
        assertFalse(vault.hasRole(vault.DEFAULT_ADMIN_ROLE(), operator));
        assertFalse(token.hasRole(token.DEFAULT_ADMIN_ROLE(), address(script)));
        assertEq(address(vault.token()), address(token));
    }

    function test_SetsTheLimits() public {
        (, DescentVault vault) = script.deploy(_config());
        assertEq(vault.maxPerRelease(), 100_000e18);
        assertEq(vault.dailyReleaseCap(), 1_000_000e18);
        assertEq(vault.dailyBurnCap(), 1_000_000e18);
    }

    function test_DeploysToTheTestnet() public {
        vm.chainId(46_630);
        (DescentToken token,) = script.deploy(_config());
        assertEq(token.totalSupply(), 100_000_000e18);
    }

    function test_RefusesMainnetAndEveryOtherChain() public {
        uint256[4] memory refused = [uint256(4663), 1, 42_161, 11_155_111];
        for (uint256 i = 0; i < refused.length; i++) {
            vm.chainId(refused[i]);
            Deploy.Config memory config = _config();
            vm.expectRevert(abi.encodeWithSelector(Deploy.ChainNotAuthorised.selector, refused[i]));
            script.deploy(config);
        }
    }

    function test_ReadsItsSettingsFromTheEnvironment() public {
        vm.setEnv("ADMIN_ADDRESS", vm.toString(admin));
        vm.setEnv("OPERATOR_ADDRESS", vm.toString(operator));
        vm.setEnv("GUARDIAN_ADDRESS", vm.toString(guardian));
        vm.setEnv("VAULT_MAX_PER_RELEASE", "5000");
        vm.setEnv("VAULT_DAILY_RELEASE_CAP", "20000");
        vm.setEnv("VAULT_DAILY_BURN_CAP", "30000");
        Deploy.Config memory config = script.configFromEnvironment();
        assertEq(config.admin, admin);
        assertEq(config.operator, operator);
        assertEq(config.guardian, guardian);
        assertEq(config.maxPerRelease, 5000e18);
        assertEq(config.dailyReleaseCap, 20_000e18);
        assertEq(config.dailyBurnCap, 30_000e18);
        assertEq(config.name, "Descent Test Token");
        assertEq(config.symbol, "tDESCENT");
    }
}
