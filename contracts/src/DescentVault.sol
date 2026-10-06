// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title The Descent's vault
/// @notice Holds every token the game holds, for its players and for its treasury. The server's
/// ledger keeps the books inside it, and the chain sees only what crosses its edge (decision
/// 0046, the Phase 10 plan):
/// - a deposit is a plain transfer in, and needs nothing here: the token's own Transfer event is
///   what the server's indexer reads;
/// - a withdrawal is `release`, sent by the server's operator key, paid at most once per id and
///   never more than the release maximum or the day's total;
/// - what the sinks burnt is destroyed by `settleBurn`, in batches, within a day's total.
/// @dev The limits are what bound the loss if the operator key is ever stolen. Until the
/// guardian pauses, a thief can send at most one day's releases and burn at most one day's
/// burns. A day is a UTC day, so across midnight two days' worth can move in a few minutes; the
/// limits are set with that in mind. The vault cannot be upgraded: a flaw means a new vault and
/// a move, which is slower, and that is the point.
contract DescentVault is AccessControl, Pausable {
    using SafeERC20 for IERC20;

    /// @notice Releases withdrawals and settles burns: the server's signer key, and nothing else.
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    /// @notice May pause the vault. Only the admin may unpause it.
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    /// @notice The game's token, the only one the vault releases or burns.
    ERC20Burnable public immutable token;

    /// @notice The most one release may send, in base units.
    uint256 public maxPerRelease;

    /// @notice The most all releases together may send in one UTC day, in base units.
    uint256 public dailyReleaseCap;

    /// @notice The most all burns together may destroy in one UTC day, in base units.
    uint256 public dailyBurnCap;

    /// @notice Whether a withdrawal id has been paid. Once true, never false.
    mapping(bytes32 id => bool) public released;

    /// @notice Whether a burn batch has been settled. Once true, never false.
    mapping(bytes32 batchId => bool) public burnSettled;

    /// @notice What releases sent on a UTC day, numbered from the epoch.
    mapping(uint256 day => uint256) public releasedOn;

    /// @notice What burns destroyed on a UTC day, numbered from the epoch.
    mapping(uint256 day => uint256) public burnedOn;

    /// @notice A withdrawal was paid: `amount` of the token to `to`, for the withdrawal `id`.
    event Released(bytes32 indexed id, address indexed to, uint256 amount);

    /// @notice A batch of the sinks' burns was destroyed.
    event BurnSettled(bytes32 indexed batchId, uint256 amount);

    /// @notice The admin set the limits.
    event LimitsChanged(uint256 maxPerRelease, uint256 dailyReleaseCap, uint256 dailyBurnCap);

    /// @notice The admin returned a token, not the game's, that was sent here by mistake.
    event Rescued(address indexed otherToken, address indexed to, uint256 amount);

    /// @notice A role or a recipient was the zero address.
    error ZeroAddress();
    /// @notice The token given has no code, so it cannot be the game's token.
    error NotAContract(address account);
    /// @notice A withdrawal or batch id was zero, which no real one is.
    error ZeroId();
    /// @notice An amount was zero.
    error ZeroAmount();
    /// @notice A release named the vault itself, which would move nothing and spend a day's total.
    error ReleaseToVault();
    /// @notice That withdrawal has already been paid.
    error AlreadyReleased(bytes32 id);
    /// @notice That burn batch has already been settled.
    error AlreadySettled(bytes32 batchId);
    /// @notice A release asked for more than one release may send.
    error OverReleaseMaximum(uint256 amount, uint256 maximum);
    /// @notice A release would take the day's releases past their total.
    error OverDailyReleaseCap(uint256 wouldBe, uint256 cap);
    /// @notice A burn would take the day's burns past their total.
    error OverDailyBurnCap(uint256 wouldBe, uint256 cap);
    /// @notice A limit was zero, or one release could send more than a whole day may.
    error BadLimits();
    /// @notice The game's token is never rescued: what the vault holds of it is the players'.
    error GameTokenNotRescuable();

    /// @param token_ The game's token.
    /// @param admin Grants roles, sets the limits, unpauses and rescues.
    /// @param operator The server's signer.
    /// @param guardian May pause.
    /// @param maxPerRelease_ The most one release may send.
    /// @param dailyReleaseCap_ The most all releases may send in a UTC day.
    /// @param dailyBurnCap_ The most all burns may destroy in a UTC day.
    constructor(
        ERC20Burnable token_,
        address admin,
        address operator,
        address guardian,
        uint256 maxPerRelease_,
        uint256 dailyReleaseCap_,
        uint256 dailyBurnCap_
    ) {
        if (admin == address(0) || operator == address(0) || guardian == address(0)) {
            revert ZeroAddress();
        }
        if (address(token_).code.length == 0) revert NotAContract(address(token_));
        token = token_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(OPERATOR_ROLE, operator);
        _grantRole(GUARDIAN_ROLE, guardian);
        _setLimits(maxPerRelease_, dailyReleaseCap_, dailyBurnCap_);
    }

    /// @notice Pays the withdrawal `id`: `amount` of the token to `to`. A withdrawal is paid at
    /// most once, however many times this is sent, which is what lets the server retry a release
    /// it never heard back about.
    function release(bytes32 id, address to, uint256 amount)
        external
        onlyRole(OPERATOR_ROLE)
        whenNotPaused
    {
        if (id == bytes32(0)) revert ZeroId();
        if (to == address(0)) revert ZeroAddress();
        if (to == address(this)) revert ReleaseToVault();
        if (amount == 0) revert ZeroAmount();
        if (released[id]) revert AlreadyReleased(id);
        if (amount > maxPerRelease) revert OverReleaseMaximum(amount, maxPerRelease);
        uint256 day = today();
        uint256 total = releasedOn[day] + amount;
        if (total > dailyReleaseCap) revert OverDailyReleaseCap(total, dailyReleaseCap);

        released[id] = true;
        releasedOn[day] = total;
        emit Released(id, to, amount);
        IERC20(address(token)).safeTransfer(to, amount);
    }

    /// @notice Destroys `amount` of the vault's tokens: what the sinks burnt on the ledger, in the
    /// batch `batchId`. A batch is settled at most once.
    function settleBurn(bytes32 batchId, uint256 amount)
        external
        onlyRole(OPERATOR_ROLE)
        whenNotPaused
    {
        if (batchId == bytes32(0)) revert ZeroId();
        if (amount == 0) revert ZeroAmount();
        if (burnSettled[batchId]) revert AlreadySettled(batchId);
        uint256 day = today();
        uint256 total = burnedOn[day] + amount;
        if (total > dailyBurnCap) revert OverDailyBurnCap(total, dailyBurnCap);

        burnSettled[batchId] = true;
        burnedOn[day] = total;
        emit BurnSettled(batchId, amount);
        token.burn(amount);
    }

    /// @notice Stops releases and burns. Deposits still arrive, because a transfer in is the
    /// token's business, not the vault's.
    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    /// @notice Starts releases and burns again. The admin's alone, so a guardian that paused in
    /// error, or was stolen, cannot undo a pause someone else needed.
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    /// @notice Sets the limits, in base units. They apply from the next release or burn.
    function setLimits(uint256 maxPerRelease_, uint256 dailyReleaseCap_, uint256 dailyBurnCap_)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        _setLimits(maxPerRelease_, dailyReleaseCap_, dailyBurnCap_);
    }

    /// @notice Returns `amount` of a token that is not the game's, sent here by mistake, to `to`.
    function rescue(IERC20 otherToken, address to, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        if (address(otherToken) == address(token)) revert GameTokenNotRescuable();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        emit Rescued(address(otherToken), to, amount);
        otherToken.safeTransfer(to, amount);
    }

    /// @notice Today, as a UTC day numbered from the epoch: the key of the daily totals.
    function today() public view returns (uint256) {
        return block.timestamp / 1 days;
    }

    function _setLimits(uint256 maxPerRelease_, uint256 dailyReleaseCap_, uint256 dailyBurnCap_)
        private
    {
        if (maxPerRelease_ == 0 || dailyBurnCap_ == 0 || maxPerRelease_ > dailyReleaseCap_) {
            revert BadLimits();
        }
        maxPerRelease = maxPerRelease_;
        dailyReleaseCap = dailyReleaseCap_;
        dailyBurnCap = dailyBurnCap_;
        emit LimitsChanged(maxPerRelease_, dailyReleaseCap_, dailyBurnCap_);
    }
}
