// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {DescentToken} from "../src/DescentToken.sol";
import {DescentVault} from "../src/DescentVault.sol";

/// The vault (decision 0046): only the operator releases and burns; a withdrawal is paid once and
/// a batch burnt once; one release and one day are both limited; the guardian pauses and only the
/// admin unpauses; and the game's own token can never be taken out by any other door.
contract DescentVaultTest is Test {
    uint256 internal constant MAX = 100_000e18;
    uint256 internal constant DAILY = 1_000_000e18;
    uint256 internal constant BURN_DAILY = 1_000_000e18;
    uint256 internal constant TREASURY = 100_000_000e18;
    /// A Tuesday afternoon, so a day boundary is never an accident of the start time.
    uint256 internal constant START = 1_791_295_200;

    DescentToken internal token;
    DescentVault internal vault;
    address internal admin = makeAddr("admin");
    address internal operator = makeAddr("operator");
    address internal guardian = makeAddr("guardian");
    address internal alice = makeAddr("alice");
    address internal mallory = makeAddr("mallory");

    event Released(bytes32 indexed id, address indexed to, uint256 amount);
    event BurnSettled(bytes32 indexed batchId, uint256 amount);
    event LimitsChanged(uint256 maxPerRelease, uint256 dailyReleaseCap, uint256 dailyBurnCap);
    event Rescued(address indexed otherToken, address indexed to, uint256 amount);

    function setUp() public {
        vm.warp(START);
        token = new DescentToken("Descent Test Token", "tDESCENT", admin);
        vault = new DescentVault(token, admin, operator, guardian, MAX, DAILY, BURN_DAILY);
        vm.prank(admin);
        token.mint(address(vault), TREASURY);
    }

    function _unauthorised(address account, bytes32 role) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(
            IAccessControl.AccessControlUnauthorizedAccount.selector, account, role
        );
    }

    function _release(bytes32 id, address to, uint256 amount) internal {
        vm.prank(operator);
        vault.release(id, to, amount);
    }

    function _burn(bytes32 batchId, uint256 amount) internal {
        vm.prank(operator);
        vault.settleBurn(batchId, amount);
    }

    // --- Construction -----------------------------------------------------------------------

    function test_ItStartsWithItsTokenRolesAndLimits() public view {
        assertEq(address(vault.token()), address(token));
        assertTrue(vault.hasRole(vault.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(vault.hasRole(vault.OPERATOR_ROLE(), operator));
        assertTrue(vault.hasRole(vault.GUARDIAN_ROLE(), guardian));
        assertFalse(vault.hasRole(vault.OPERATOR_ROLE(), admin));
        assertFalse(vault.hasRole(vault.DEFAULT_ADMIN_ROLE(), operator));
        assertEq(vault.maxPerRelease(), MAX);
        assertEq(vault.dailyReleaseCap(), DAILY);
        assertEq(vault.dailyBurnCap(), BURN_DAILY);
        assertFalse(vault.paused());
        assertEq(token.balanceOf(address(vault)), TREASURY);
    }

    function test_RefusesAZeroAdminOperatorOrGuardian() public {
        vm.expectRevert(DescentVault.ZeroAddress.selector);
        new DescentVault(token, address(0), operator, guardian, MAX, DAILY, BURN_DAILY);
        vm.expectRevert(DescentVault.ZeroAddress.selector);
        new DescentVault(token, admin, address(0), guardian, MAX, DAILY, BURN_DAILY);
        vm.expectRevert(DescentVault.ZeroAddress.selector);
        new DescentVault(token, admin, operator, address(0), MAX, DAILY, BURN_DAILY);
    }

    function test_RefusesATokenThatIsNotAContract() public {
        vm.expectRevert(abi.encodeWithSelector(DescentVault.NotAContract.selector, alice));
        new DescentVault(DescentToken(alice), admin, operator, guardian, MAX, DAILY, BURN_DAILY);
    }

    function test_RefusesLimitsThatMakeNoSense() public {
        vm.expectRevert(DescentVault.BadLimits.selector);
        new DescentVault(token, admin, operator, guardian, 0, DAILY, BURN_DAILY);
        vm.expectRevert(DescentVault.BadLimits.selector);
        new DescentVault(token, admin, operator, guardian, MAX, DAILY, 0);
        vm.expectRevert(DescentVault.BadLimits.selector);
        new DescentVault(token, admin, operator, guardian, DAILY + 1, DAILY, BURN_DAILY);
    }

    function test_RefusesEther() public {
        vm.deal(address(this), 1 ether);
        (bool worked,) = address(vault).call{value: 1 ether}("");
        assertFalse(worked);
        assertEq(address(vault).balance, 0);
    }

    // --- Releases ---------------------------------------------------------------------------

    function test_TheOperatorReleasesAWithdrawal() public {
        bytes32 id = keccak256("withdrawal-1");
        vm.expectEmit(address(vault));
        emit Released(id, alice, 2500e18);
        _release(id, alice, 2500e18);
        assertEq(token.balanceOf(alice), 2500e18);
        assertEq(token.balanceOf(address(vault)), TREASURY - 2500e18);
        assertTrue(vault.released(id));
        assertEq(vault.releasedOn(vault.today()), 2500e18);
    }

    function test_NobodyElseReleases() public {
        bytes32 role = vault.OPERATOR_ROLE();
        address[3] memory others = [admin, guardian, mallory];
        for (uint256 i = 0; i < others.length; i++) {
            vm.prank(others[i]);
            vm.expectRevert(_unauthorised(others[i], role));
            vault.release(keccak256("withdrawal-1"), others[i], 1e18);
        }
        assertEq(token.balanceOf(address(vault)), TREASURY);
    }

    function test_AWithdrawalIsPaidOnceHoweverOftenItIsSent() public {
        bytes32 id = keccak256("withdrawal-1");
        _release(id, alice, 1000e18);
        vm.prank(operator);
        vm.expectRevert(abi.encodeWithSelector(DescentVault.AlreadyReleased.selector, id));
        vault.release(id, alice, 1000e18);
        vm.prank(operator);
        vm.expectRevert(abi.encodeWithSelector(DescentVault.AlreadyReleased.selector, id));
        vault.release(id, mallory, 1e18);
        assertEq(token.balanceOf(alice), 1000e18);
        assertEq(token.balanceOf(mallory), 0);
    }

    function test_RefusesAZeroIdAZeroAmountOrABadRecipient() public {
        vm.startPrank(operator);
        vm.expectRevert(DescentVault.ZeroId.selector);
        vault.release(bytes32(0), alice, 1e18);
        vm.expectRevert(DescentVault.ZeroAmount.selector);
        vault.release(keccak256("a"), alice, 0);
        vm.expectRevert(DescentVault.ZeroAddress.selector);
        vault.release(keccak256("a"), address(0), 1e18);
        vm.expectRevert(DescentVault.ReleaseToVault.selector);
        vault.release(keccak256("a"), address(vault), 1e18);
        vm.stopPrank();
        assertFalse(vault.released(keccak256("a")));
    }

    function test_RefusesMoreThanTheMaximumAtOnce() public {
        vm.prank(operator);
        vm.expectRevert(
            abi.encodeWithSelector(DescentVault.OverReleaseMaximum.selector, MAX + 1, MAX)
        );
        vault.release(keccak256("big"), alice, MAX + 1);
        _release(keccak256("exact"), alice, MAX);
        assertEq(token.balanceOf(alice), MAX);
    }

    function test_RefusesPastTheDaysTotal() public {
        for (uint256 i = 0; i < DAILY / MAX; i++) {
            _release(keccak256(abi.encode("day-one", i)), alice, MAX);
        }
        vm.prank(operator);
        vm.expectRevert(
            abi.encodeWithSelector(DescentVault.OverDailyReleaseCap.selector, DAILY + 1, DAILY)
        );
        vault.release(keccak256("one-more"), alice, 1);
        assertEq(vault.releasedOn(vault.today()), DAILY);
    }

    function test_TheDaysTotalStartsAgainAtMidnight() public {
        for (uint256 i = 0; i < DAILY / MAX; i++) {
            _release(keccak256(abi.encode("day-one", i)), alice, MAX);
        }
        uint256 dayOne = vault.today();
        vm.warp((dayOne + 1) * 1 days);
        _release(keccak256("day-two"), alice, MAX);
        assertEq(vault.releasedOn(dayOne), DAILY);
        assertEq(vault.releasedOn(dayOne + 1), MAX);
    }

    function test_CannotReleaseWhatItDoesNotHold() public {
        DescentVault empty =
            new DescentVault(token, admin, operator, guardian, MAX, DAILY, BURN_DAILY);
        vm.prank(admin);
        token.mint(address(empty), 10e18);
        vm.prank(operator);
        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InsufficientBalance.selector, address(empty), 10e18, 11e18
            )
        );
        empty.release(keccak256("too-much"), alice, 11e18);
        assertFalse(empty.released(keccak256("too-much")));
    }

    function testFuzz_ReleasesExactlyWhatWasAsked(bytes32 id, address to, uint256 amount) public {
        vm.assume(id != bytes32(0));
        vm.assume(to != address(0) && to != address(vault));
        amount = bound(amount, 1, MAX);
        uint256 before = token.balanceOf(to);
        _release(id, to, amount);
        assertEq(token.balanceOf(to), before + amount);
        assertEq(token.balanceOf(address(vault)), TREASURY - amount);
    }

    /// Twenty four releases of up to the maximum average more than a day's total, so about half
    /// the runs cross it.
    function testFuzz_ADayNeverPaysPastItsTotal(uint256[24] memory amounts) public {
        uint256 paid = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            uint256 amount = bound(amounts[i], 1, MAX);
            vm.prank(operator);
            if (paid + amount > DAILY) {
                vm.expectRevert(
                    abi.encodeWithSelector(
                        DescentVault.OverDailyReleaseCap.selector, paid + amount, DAILY
                    )
                );
                vault.release(keccak256(abi.encode(i)), alice, amount);
            } else {
                vault.release(keccak256(abi.encode(i)), alice, amount);
                paid += amount;
            }
        }
        assertEq(vault.releasedOn(vault.today()), paid);
        assertLe(paid, DAILY);
        assertEq(token.balanceOf(alice), paid);
    }

    // --- Burns ------------------------------------------------------------------------------

    function test_TheOperatorSettlesABurn() public {
        bytes32 batch = keccak256("burns-2026-10-06");
        vm.expectEmit(address(vault));
        emit BurnSettled(batch, 4200e18);
        _burn(batch, 4200e18);
        assertEq(token.totalSupply(), TREASURY - 4200e18);
        assertEq(token.balanceOf(address(vault)), TREASURY - 4200e18);
        assertTrue(vault.burnSettled(batch));
        assertEq(vault.burnedOn(vault.today()), 4200e18);
    }

    function test_NobodyElseBurns() public {
        bytes32 role = vault.OPERATOR_ROLE();
        address[3] memory others = [admin, guardian, mallory];
        for (uint256 i = 0; i < others.length; i++) {
            vm.prank(others[i]);
            vm.expectRevert(_unauthorised(others[i], role));
            vault.settleBurn(keccak256("batch"), 1e18);
        }
        assertEq(token.totalSupply(), TREASURY);
    }

    function test_ABatchIsBurntOnce() public {
        bytes32 batch = keccak256("burns-2026-10-06");
        _burn(batch, 100e18);
        vm.prank(operator);
        vm.expectRevert(abi.encodeWithSelector(DescentVault.AlreadySettled.selector, batch));
        vault.settleBurn(batch, 100e18);
        assertEq(token.totalSupply(), TREASURY - 100e18);
    }

    function test_RefusesBurnsPastTheDaysTotalUntilMidnight() public {
        _burn(keccak256("most"), BURN_DAILY - 1);
        vm.prank(operator);
        vm.expectRevert(
            abi.encodeWithSelector(
                DescentVault.OverDailyBurnCap.selector, BURN_DAILY + 1, BURN_DAILY
            )
        );
        vault.settleBurn(keccak256("two-more"), 2);
        vm.warp((vault.today() + 1) * 1 days);
        _burn(keccak256("two-more"), 2);
        assertEq(token.totalSupply(), TREASURY - BURN_DAILY - 1);
    }

    function test_RefusesAZeroBatchOrAmount() public {
        vm.startPrank(operator);
        vm.expectRevert(DescentVault.ZeroId.selector);
        vault.settleBurn(bytes32(0), 1e18);
        vm.expectRevert(DescentVault.ZeroAmount.selector);
        vault.settleBurn(keccak256("batch"), 0);
        vm.stopPrank();
    }

    function test_ReleasesAndBurnsHaveSeparateIdsAndTotals() public {
        bytes32 same = keccak256("same-id");
        _release(same, alice, MAX);
        _burn(same, BURN_DAILY);
        assertTrue(vault.released(same));
        assertTrue(vault.burnSettled(same));
        assertEq(vault.releasedOn(vault.today()), MAX);
        assertEq(vault.burnedOn(vault.today()), BURN_DAILY);
    }

    // --- Pausing ----------------------------------------------------------------------------

    function test_TheGuardianPausesAndOnlyTheAdminUnpauses() public {
        // Read before the prank: a call made to read a role would use the prank up.
        bytes32 guardianRole = vault.GUARDIAN_ROLE();
        bytes32 adminRole = vault.DEFAULT_ADMIN_ROLE();
        vm.prank(mallory);
        vm.expectRevert(_unauthorised(mallory, guardianRole));
        vault.pause();

        vm.prank(guardian);
        vault.pause();
        assertTrue(vault.paused());

        vm.prank(guardian);
        vm.expectRevert(_unauthorised(guardian, adminRole));
        vault.unpause();

        vm.prank(admin);
        vault.unpause();
        assertFalse(vault.paused());
    }

    function test_APausedVaultMovesNothing() public {
        vm.prank(guardian);
        vault.pause();
        vm.startPrank(operator);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vault.release(keccak256("w"), alice, 1e18);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vault.settleBurn(keccak256("b"), 1e18);
        vm.stopPrank();
        assertEq(token.balanceOf(address(vault)), TREASURY);
        assertEq(token.totalSupply(), TREASURY);
    }

    function test_DepositsStillArriveWhilePaused() public {
        _release(keccak256("w"), alice, 500e18);
        vm.prank(guardian);
        vault.pause();
        vm.prank(alice);
        IERC20(address(token)).transfer(address(vault), 500e18);
        assertEq(token.balanceOf(address(vault)), TREASURY);
    }

    function test_AWithdrawalRefusedWhilePausedCanBePaidAfter() public {
        bytes32 id = keccak256("w");
        vm.prank(guardian);
        vault.pause();
        vm.prank(operator);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vault.release(id, alice, 1e18);
        vm.prank(admin);
        vault.unpause();
        _release(id, alice, 1e18);
        assertEq(token.balanceOf(alice), 1e18);
    }

    // --- Limits -----------------------------------------------------------------------------

    function test_TheAdminChangesTheLimitsAndTheyApplyAtOnce() public {
        vm.expectEmit(address(vault));
        emit LimitsChanged(10e18, 20e18, 30e18);
        vm.prank(admin);
        vault.setLimits(10e18, 20e18, 30e18);
        assertEq(vault.maxPerRelease(), 10e18);
        vm.prank(operator);
        vm.expectRevert(
            abi.encodeWithSelector(DescentVault.OverReleaseMaximum.selector, 11e18, 10e18)
        );
        vault.release(keccak256("w"), alice, 11e18);
    }

    function test_NobodyElseChangesTheLimits() public {
        bytes32 role = vault.DEFAULT_ADMIN_ROLE();
        address[3] memory others = [operator, guardian, mallory];
        for (uint256 i = 0; i < others.length; i++) {
            vm.prank(others[i]);
            vm.expectRevert(_unauthorised(others[i], role));
            vault.setLimits(type(uint128).max, type(uint128).max, type(uint128).max);
        }
        assertEq(vault.maxPerRelease(), MAX);
    }

    function test_TheAdminCannotSetLimitsThatMakeNoSense() public {
        vm.startPrank(admin);
        vm.expectRevert(DescentVault.BadLimits.selector);
        vault.setLimits(0, DAILY, BURN_DAILY);
        vm.expectRevert(DescentVault.BadLimits.selector);
        vault.setLimits(DAILY + 1, DAILY, BURN_DAILY);
        vm.expectRevert(DescentVault.BadLimits.selector);
        vault.setLimits(MAX, DAILY, 0);
        vm.stopPrank();
    }

    // --- Rescue -----------------------------------------------------------------------------

    function test_TheAdminReturnsAnotherTokenSentByMistake() public {
        DescentToken stray = new DescentToken("Stray", "STRAY", admin);
        vm.prank(admin);
        stray.mint(address(vault), 7e18);
        vm.expectEmit(address(vault));
        emit Rescued(address(stray), alice, 7e18);
        vm.prank(admin);
        vault.rescue(IERC20(address(stray)), alice, 7e18);
        assertEq(stray.balanceOf(alice), 7e18);
    }

    function test_TheGameTokenIsNeverRescued() public {
        vm.prank(admin);
        vm.expectRevert(DescentVault.GameTokenNotRescuable.selector);
        vault.rescue(IERC20(address(token)), admin, 1e18);
        assertEq(token.balanceOf(address(vault)), TREASURY);
    }

    function test_NobodyElseRescues() public {
        DescentToken stray = new DescentToken("Stray", "STRAY", admin);
        vm.prank(admin);
        stray.mint(address(vault), 7e18);
        bytes32 role = vault.DEFAULT_ADMIN_ROLE();
        vm.prank(operator);
        vm.expectRevert(_unauthorised(operator, role));
        vault.rescue(IERC20(address(stray)), operator, 7e18);
    }

    // --- Roles ------------------------------------------------------------------------------

    function test_TheAdminReplacesTheOperator() public {
        bytes32 role = vault.OPERATOR_ROLE();
        address replacement = makeAddr("replacement");
        vm.startPrank(admin);
        vault.grantRole(role, replacement);
        vault.revokeRole(role, operator);
        vm.stopPrank();

        vm.prank(operator);
        vm.expectRevert(_unauthorised(operator, role));
        vault.release(keccak256("w"), alice, 1e18);
        vm.prank(replacement);
        vault.release(keccak256("w"), alice, 1e18);
        assertEq(token.balanceOf(alice), 1e18);
    }

    function test_TheOperatorCannotGrantItselfMore() public {
        bytes32 adminRole = vault.DEFAULT_ADMIN_ROLE();
        bytes32 guardianRole = vault.GUARDIAN_ROLE();
        vm.prank(operator);
        vm.expectRevert(_unauthorised(operator, adminRole));
        vault.grantRole(guardianRole, operator);
    }
}
