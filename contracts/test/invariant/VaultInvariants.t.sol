// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {DescentToken} from "../../src/DescentToken.sol";
import {DescentVault} from "../../src/DescentVault.sol";
import {VaultHandler} from "./VaultHandler.sol";

/// What must hold however the token and the vault are driven (decision 0046, the Phase 10
/// plan's contract tests): the supply never passes the cap; a withdrawal is never paid twice nor
/// a batch burnt twice; no day pays or burns past its total; a paused vault moves nothing; and
/// the vault's balance and the supply always agree with an independent count of every movement.
contract VaultInvariantsTest is Test {
    uint256 internal constant TREASURY = 100_000_000e18;

    DescentToken internal token;
    DescentVault internal vault;
    VaultHandler internal handler;

    function setUp() public {
        address admin = makeAddr("admin");
        address operator = makeAddr("operator");
        address guardian = makeAddr("guardian");
        vm.warp(1_791_295_200);
        token = new DescentToken("Descent Test Token", "tDESCENT", admin);
        // Daily totals of three releases' worth, tighter than the owner's placeholders, so that
        // random runs press against them often rather than almost never.
        vault =
            new DescentVault(token, admin, operator, guardian, 100_000e18, 300_000e18, 300_000e18);
        vm.prank(admin);
        token.mint(address(vault), TREASURY);
        handler = new VaultHandler(token, vault, admin, operator, guardian);

        bytes4[] memory actions = new bytes4[](8);
        actions[0] = VaultHandler.release.selector;
        actions[1] = VaultHandler.settleBurn.selector;
        actions[2] = VaultHandler.deposit.selector;
        actions[3] = VaultHandler.burnOwn.selector;
        actions[4] = VaultHandler.mintToAPlayer.selector;
        actions[5] = VaultHandler.pause.selector;
        actions[6] = VaultHandler.unpause.selector;
        actions[7] = VaultHandler.passTime.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: actions}));
        targetContract(address(handler));
    }

    /// The invariants mean something only if the handler really moves tokens, so each of its
    /// actions is shown to work when called by hand, and to move nothing while paused.
    function test_TheHandlerReallyMovesTokens() public {
        handler.release(1, 0, 60_000e18);
        handler.settleBurn(1, 2000e18);
        handler.deposit(0, 1000e18);
        handler.burnOwn(0, 500e18);
        handler.mintToAPlayer(1, 10_000e18);
        assertEq(handler.released(), 60_000e18);
        assertEq(handler.burnedByVault(), 2000e18);
        assertEq(handler.deposited(), 1000e18);
        assertEq(handler.burnedByPlayers(), 500e18);
        assertEq(handler.mintedOutside(), 10_000e18);

        handler.pause(0);
        handler.release(2, 0, 60_000e18);
        handler.settleBurn(2, 2000e18);
        assertEq(handler.released(), 60_000e18);
        assertEq(handler.burnedByVault(), 2000e18);
        assertFalse(handler.movedWhilePaused());
    }

    function invariant_TheSupplyNeverPassesTheCap() public view {
        assertLe(token.totalSupply(), token.CAP());
    }

    function invariant_NoWithdrawalIsPaidTwice() public view {
        uint256 count = handler.releaseCount();
        for (uint256 i = 0; i < count; i++) {
            assertEq(handler.timesPaid(handler.releaseIds(i)), 1);
        }
    }

    function invariant_NoBatchIsBurntTwice() public view {
        uint256 count = handler.burnCount();
        for (uint256 i = 0; i < count; i++) {
            assertEq(handler.timesBurnt(handler.burnIds(i)), 1);
        }
    }

    function invariant_NoDayPaysOrBurnsPastItsTotal() public view {
        uint256 count = handler.dayCount();
        for (uint256 i = 0; i < count; i++) {
            uint256 day = handler.touchedDays(i);
            assertLe(vault.releasedOn(day), vault.dailyReleaseCap());
            assertLe(vault.burnedOn(day), vault.dailyBurnCap());
        }
    }

    function invariant_APausedVaultMovesNothing() public view {
        assertFalse(handler.movedWhilePaused());
    }

    function invariant_TheVaultHoldsWhatTheBooksSay() public view {
        assertEq(
            token.balanceOf(address(vault)),
            TREASURY + handler.deposited() - handler.released() - handler.burnedByVault()
        );
    }

    function invariant_TheSupplyIsWhatWasMintedLessWhatWasBurnt() public view {
        assertEq(
            token.totalSupply(),
            TREASURY + handler.mintedOutside() - handler.burnedByVault() - handler.burnedByPlayers()
        );
    }
}
