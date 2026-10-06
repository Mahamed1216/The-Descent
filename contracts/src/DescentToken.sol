// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";

/// @title The Descent's token
/// @notice The one currency of decision 0013: an ERC-20 hard capped at a billion, which anyone
/// may burn from what they hold, and which only the minter role may mint. Decision 0046.
/// @dev Three things are missing on purpose. There is no pause, no freeze or blocklist, and no
/// upgrade path: a power to stop or seize a token everyone holds is a power nobody should have
/// to trust, so the emergency stop lives on the vault instead. The cap is a constant rather than
/// a constructor argument, so no deployment can get it wrong.
contract DescentToken is ERC20Capped, ERC20Burnable, AccessControl {
    /// @notice A billion whole tokens, in base units: the cap decision 0013 set.
    uint256 public constant CAP = 1_000_000_000 * 10 ** 18;

    /// @notice May mint, up to the cap and never past it. On testnet the admin holds it, to put
    /// the treasury into the vault and test tokens into testers' wallets; on mainnet who holds
    /// it, if anyone, is the owner's decision. Renouncing it and the admin role fixes the supply
    /// for good.
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");

    /// @notice The admin given was the zero address, which would leave the roles ungoverned.
    error ZeroAdmin();

    /// @param name_ The token's name; a placeholder until the owner names it.
    /// @param symbol_ The token's symbol; a placeholder until the owner names it.
    /// @param admin Holds the admin and minter roles.
    constructor(string memory name_, string memory symbol_, address admin)
        ERC20(name_, symbol_)
        ERC20Capped(CAP)
    {
        if (admin == address(0)) revert ZeroAdmin();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MINTER_ROLE, admin);
    }

    /// @notice Mints `amount` to `to`. Reverts if it would pass the cap.
    function mint(address to, uint256 amount) external onlyRole(MINTER_ROLE) {
        _mint(to, amount);
    }

    /// @dev ERC20Capped checks the cap here, on every mint.
    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Capped)
    {
        super._update(from, to, value);
    }
}
