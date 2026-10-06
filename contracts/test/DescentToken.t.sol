// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {DescentToken} from "../src/DescentToken.sol";

/// The token (decision 0046): named, capped at a billion, minted only by the minter role and
/// never past the cap, burnable by whoever holds it, and with no way to pause or seize it.
contract DescentTokenTest is Test {
    uint256 internal constant CAP = 1_000_000_000e18;

    DescentToken internal token;
    address internal admin = makeAddr("admin");
    address internal alice = makeAddr("alice");
    address internal mallory = makeAddr("mallory");

    function setUp() public {
        token = new DescentToken("Descent Test Token", "tDESCENT", admin);
    }

    function test_ItIsNamedAndCappedAtABillion() public view {
        assertEq(token.name(), "Descent Test Token");
        assertEq(token.symbol(), "tDESCENT");
        assertEq(token.decimals(), 18);
        assertEq(token.cap(), CAP);
        assertEq(token.CAP(), CAP);
        assertEq(token.totalSupply(), 0);
    }

    function test_TheAdminHoldsTheAdminAndMinterRoles() public view {
        assertTrue(token.hasRole(token.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(token.hasRole(token.MINTER_ROLE(), admin));
        assertFalse(token.hasRole(token.MINTER_ROLE(), address(this)));
    }

    function test_RefusesAZeroAdmin() public {
        vm.expectRevert(DescentToken.ZeroAdmin.selector);
        new DescentToken("Descent Test Token", "tDESCENT", address(0));
    }

    function test_TheMinterMints() public {
        vm.prank(admin);
        token.mint(alice, 50_000e18);
        assertEq(token.balanceOf(alice), 50_000e18);
        assertEq(token.totalSupply(), 50_000e18);
    }

    function test_NobodyElseMints() public {
        bytes32 minter = token.MINTER_ROLE();
        vm.prank(mallory);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, mallory, minter
            )
        );
        token.mint(mallory, 1);
    }

    function test_MintingStopsAtTheCap() public {
        vm.startPrank(admin);
        token.mint(alice, CAP);
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20ExceededCap.selector, CAP + 1, CAP));
        token.mint(alice, 1);
        vm.stopPrank();
        assertEq(token.totalSupply(), CAP);
    }

    function testFuzz_MintsUpToTheCapAndNeverPast(uint256 first, uint256 second) public {
        first = bound(first, 0, CAP);
        second = bound(second, 1, CAP);
        vm.startPrank(admin);
        token.mint(alice, first);
        if (first + second > CAP) {
            vm.expectRevert(
                abi.encodeWithSelector(ERC20Capped.ERC20ExceededCap.selector, first + second, CAP)
            );
            token.mint(alice, second);
            assertEq(token.totalSupply(), first);
        } else {
            token.mint(alice, second);
            assertEq(token.totalSupply(), first + second);
        }
        vm.stopPrank();
        assertLe(token.totalSupply(), CAP);
    }

    function test_HoldersBurnTheirOwn() public {
        vm.prank(admin);
        token.mint(alice, 1000e18);
        vm.prank(alice);
        token.burn(400e18);
        assertEq(token.balanceOf(alice), 600e18);
        assertEq(token.totalSupply(), 600e18);
    }

    function test_BurningSomeoneElsesTakesTheirAllowance() public {
        vm.prank(admin);
        token.mint(alice, 1000e18);
        vm.prank(mallory);
        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InsufficientAllowance.selector, mallory, 0, 100e18
            )
        );
        token.burnFrom(alice, 100e18);

        vm.prank(alice);
        token.approve(mallory, 100e18);
        vm.prank(mallory);
        token.burnFrom(alice, 100e18);
        assertEq(token.balanceOf(alice), 900e18);
    }

    function test_BurningFreesRoomUnderTheCap() public {
        vm.startPrank(admin);
        token.mint(admin, CAP);
        token.burn(10e18);
        token.mint(alice, 10e18);
        vm.stopPrank();
        assertEq(token.totalSupply(), CAP);
    }

    function test_TheAdminCanTakeTheMinterRoleAway() public {
        bytes32 minter = token.MINTER_ROLE();
        vm.startPrank(admin);
        token.grantRole(minter, alice);
        token.revokeRole(minter, alice);
        vm.stopPrank();
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, alice, minter
            )
        );
        token.mint(alice, 1);
    }

    function test_RenouncingEveryRoleFixesTheSupplyForGood() public {
        bytes32 minter = token.MINTER_ROLE();
        bytes32 adminRole = token.DEFAULT_ADMIN_ROLE();
        vm.startPrank(admin);
        token.mint(admin, 100_000_000e18);
        token.renounceRole(minter, admin);
        token.renounceRole(adminRole, admin);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, admin, minter
            )
        );
        token.mint(admin, 1);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, admin, adminRole
            )
        );
        token.grantRole(minter, admin);
        vm.stopPrank();
        assertEq(token.totalSupply(), 100_000_000e18);
    }

    function test_NothingCanPauseFreezeOrUpgradeIt() public {
        string[4] memory powers =
            ["pause()", "blacklist(address)", "freeze(address)", "upgradeToAndCall(address,bytes)"];
        for (uint256 i = 0; i < powers.length; i++) {
            (bool worked,) = address(token).call(abi.encodeWithSignature(powers[i], alice));
            assertFalse(worked, powers[i]);
        }
    }
}
