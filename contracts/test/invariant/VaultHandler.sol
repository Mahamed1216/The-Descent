// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {DescentToken} from "../../src/DescentToken.sol";
import {DescentVault} from "../../src/DescentVault.sol";

/// Drives the token and the vault the way the server, players, the guardian and time would, in
/// any order the fuzzer likes, and keeps its own books to check the contracts' against.
///
/// A third of releases and burns reuse an id that has already worked, which the vault must
/// refuse; mints are tried past the cap; the vault is paused and unpaused at random, and every
/// action is tried while it is paused.
contract VaultHandler is Test {
    DescentToken public immutable token;
    DescentVault public immutable vault;
    address internal immutable admin;
    address internal immutable operator;
    address internal immutable guardian;
    address[3] internal players;

    /// What the handler has seen move, by its own count.
    uint256 public deposited;
    uint256 public released;
    uint256 public burnedByVault;
    uint256 public burnedByPlayers;
    uint256 public mintedOutside;
    /// Set if a release or a burn ever worked while the vault was paused.
    bool public movedWhilePaused;

    mapping(bytes32 id => uint256) public timesPaid;
    mapping(bytes32 batchId => uint256) public timesBurnt;
    bytes32[] public releaseIds;
    bytes32[] public burnIds;
    uint256[] public touchedDays;
    mapping(uint256 day => bool) internal touched;

    constructor(
        DescentToken token_,
        DescentVault vault_,
        address admin_,
        address operator_,
        address guardian_
    ) {
        token = token_;
        vault = vault_;
        admin = admin_;
        operator = operator_;
        guardian = guardian_;
        players = [makeAddr("player-one"), makeAddr("player-two"), makeAddr("player-three")];
    }

    function release(uint256 seed, uint256 playerSeed, uint256 amount) external {
        bytes32 id = _id(seed, releaseIds);
        address to = players[playerSeed % players.length];
        // Half the maximum or more, so a few releases are enough to reach a day's total.
        amount = bound(amount, vault.maxPerRelease() / 2, vault.maxPerRelease());
        bool paused = vault.paused();
        vm.prank(operator);
        try vault.release(id, to, amount) {
            if (paused) movedWhilePaused = true;
            timesPaid[id] += 1;
            releaseIds.push(id);
            released += amount;
            _touch();
        } catch {}
    }

    function settleBurn(uint256 seed, uint256 amount) external {
        bytes32 batchId = _id(seed, burnIds);
        amount = bound(amount, 1, vault.dailyBurnCap());
        bool paused = vault.paused();
        vm.prank(operator);
        try vault.settleBurn(batchId, amount) {
            if (paused) movedWhilePaused = true;
            timesBurnt[batchId] += 1;
            burnIds.push(batchId);
            burnedByVault += amount;
            _touch();
        } catch {}
    }

    /// A player sends some of what they hold back into the vault: a deposit.
    function deposit(uint256 playerSeed, uint256 amount) external {
        address player = players[playerSeed % players.length];
        amount = bound(amount, 0, token.balanceOf(player));
        if (amount == 0) return;
        vm.prank(player);
        require(token.transfer(address(vault), amount), "the transfer failed");
        deposited += amount;
    }

    /// A player burns some of what they hold, outside the vault.
    function burnOwn(uint256 playerSeed, uint256 amount) external {
        address player = players[playerSeed % players.length];
        amount = bound(amount, 0, token.balanceOf(player));
        if (amount == 0) return;
        vm.prank(player);
        token.burn(amount);
        burnedByPlayers += amount;
    }

    /// The admin mints to a player, as testnet does for testers; past the cap it must fail.
    function mintToAPlayer(uint256 playerSeed, uint256 amount) external {
        amount = bound(amount, 1, token.CAP());
        vm.prank(admin);
        try token.mint(players[playerSeed % players.length], amount) {
            mintedOutside += amount;
        } catch {}
    }

    /// Pauses a quarter of the times it is asked, so the vault spends most of a run open and
    /// the limits see enough traffic, while every action is still tried against a paused vault.
    function pause(uint256 seed) external {
        if (vault.paused() || seed % 4 != 0) return;
        vm.prank(guardian);
        vault.pause();
    }

    function unpause() external {
        if (!vault.paused()) return;
        vm.prank(admin);
        vault.unpause();
    }

    function passTime(uint256 seconds_) external {
        // Short steps, so most days see enough releases and burns to press against their totals.
        vm.warp(block.timestamp + bound(seconds_, 1 minutes, 12 hours));
    }

    function releaseCount() external view returns (uint256) {
        return releaseIds.length;
    }

    function burnCount() external view returns (uint256) {
        return burnIds.length;
    }

    function dayCount() external view returns (uint256) {
        return touchedDays.length;
    }

    /// A third of the time an id that has already worked, which the vault must refuse.
    function _id(uint256 seed, bytes32[] storage used) internal view returns (bytes32) {
        if (used.length > 0 && seed % 3 == 0) return used[seed % used.length];
        return keccak256(abi.encode(seed, used.length, block.timestamp));
    }

    function _touch() internal {
        uint256 day = vault.today();
        if (touched[day]) return;
        touched[day] = true;
        touchedDays.push(day);
    }
}
