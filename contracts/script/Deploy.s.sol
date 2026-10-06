// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Script} from "forge-std/Script.sol";
import {DescentToken} from "../src/DescentToken.sol";
import {DescentVault} from "../src/DescentVault.sol";

/// @title Deploys the token and the vault, and mints the treasury into the vault
/// @notice Decision 0046 and the Phase 10 plan. It reads only public values from the
/// environment, addresses and limits; the key that signs comes from the command line, an
/// encrypted Foundry keystore on testnet and Anvil's own unlocked account locally, and never
/// from a file in this repository:
///   ADMIN_ADDRESS            required: signs the deployment, holds the admin and minter roles
///   OPERATOR_ADDRESS         required: the server's signer, which releases and burns
///   GUARDIAN_ADDRESS         may pause the vault; the admin when unset
///   TOKEN_NAME, TOKEN_SYMBOL placeholders when unset
///   VAULT_MAX_PER_RELEASE, VAULT_DAILY_RELEASE_CAP, VAULT_DAILY_BURN_CAP
///                            whole tokens; the owner's testnet placeholders when unset
/// It refuses every chain but a local Anvil and Robinhood Chain Testnet: no mainnet deployment
/// is authorised, and a script that cannot do one is a better guard than a note saying not to.
contract Deploy is Script {
    /// @notice The treasury, a tenth of the cap, minted straight into the vault. The ledger's
    /// genesis (services/game-api/migrations/0003) holds the same amount, and a service test
    /// holds the two together.
    uint256 public constant TREASURY = 100_000_000 * 10 ** 18;

    /// @notice A local Anvil chain.
    uint256 public constant ANVIL = 31_337;

    /// @notice Robinhood Chain Testnet.
    uint256 public constant TESTNET = 46_630;

    /// @notice What a deployment needs. Limits are in base units.
    struct Config {
        address admin;
        address operator;
        address guardian;
        string name;
        string symbol;
        uint256 maxPerRelease;
        uint256 dailyReleaseCap;
        uint256 dailyBurnCap;
    }

    /// @notice This chain is neither a local Anvil nor Robinhood Chain Testnet.
    error ChainNotAuthorised(uint256 chainId);

    /// @notice Deploys from the environment and writes `deployments/<chain id>.json`.
    function run() external returns (DescentToken token, DescentVault vault) {
        Config memory config = configFromEnvironment();
        uint256 startBlock = block.number;
        (token, vault) = deploy(config);
        _record(config, token, vault, startBlock);
    }

    /// @notice Deploys the token and the vault and mints the treasury into the vault, signed by
    /// the admin, who must hold the minter role for the last step; the token grants it.
    function deploy(Config memory config) public returns (DescentToken token, DescentVault vault) {
        if (block.chainid != ANVIL && block.chainid != TESTNET) {
            revert ChainNotAuthorised(block.chainid);
        }
        vm.startBroadcast(config.admin);
        token = new DescentToken(config.name, config.symbol, config.admin);
        vault = new DescentVault(
            token,
            config.admin,
            config.operator,
            config.guardian,
            config.maxPerRelease,
            config.dailyReleaseCap,
            config.dailyBurnCap
        );
        token.mint(address(vault), TREASURY);
        vm.stopBroadcast();
    }

    /// @notice Reads the deployment's settings, all public, from the environment.
    function configFromEnvironment() public view returns (Config memory config) {
        config.admin = vm.envAddress("ADMIN_ADDRESS");
        config.operator = vm.envAddress("OPERATOR_ADDRESS");
        config.guardian = vm.envOr("GUARDIAN_ADDRESS", config.admin);
        config.name = vm.envOr("TOKEN_NAME", string("Descent Test Token"));
        config.symbol = vm.envOr("TOKEN_SYMBOL", string("tDESCENT"));
        config.maxPerRelease = _tokens("VAULT_MAX_PER_RELEASE", 100_000);
        config.dailyReleaseCap = _tokens("VAULT_DAILY_RELEASE_CAP", 1_000_000);
        config.dailyBurnCap = _tokens("VAULT_DAILY_BURN_CAP", 1_000_000);
    }

    /// @dev Whole tokens from the environment, in base units.
    function _tokens(string memory name, uint256 fallbackTokens) private view returns (uint256) {
        return vm.envOr(name, fallbackTokens) * 10 ** 18;
    }

    /// @dev What the server needs to find the contracts: their addresses, who holds what, and the
    /// block its indexer starts reading from, at or before the deployment.
    function _record(
        Config memory config,
        DescentToken token,
        DescentVault vault,
        uint256 startBlock
    ) private {
        string memory key = "deployment";
        vm.serializeUint(key, "chainId", block.chainid);
        vm.serializeUint(key, "startBlock", startBlock);
        vm.serializeAddress(key, "token", address(token));
        vm.serializeAddress(key, "vault", address(vault));
        vm.serializeAddress(key, "admin", config.admin);
        vm.serializeAddress(key, "operator", config.operator);
        vm.serializeAddress(key, "guardian", config.guardian);
        vm.serializeString(key, "name", config.name);
        vm.serializeString(key, "symbol", config.symbol);
        vm.serializeUint(key, "treasury", TREASURY);
        vm.serializeUint(key, "maxPerRelease", config.maxPerRelease);
        vm.serializeUint(key, "dailyReleaseCap", config.dailyReleaseCap);
        string memory json = vm.serializeUint(key, "dailyBurnCap", config.dailyBurnCap);
        vm.writeJson(json, string.concat("deployments/", vm.toString(block.chainid), ".json"));
    }
}
