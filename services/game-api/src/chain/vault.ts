/**
 * What the service knows of the vault's interface (decision 0046): the calls the signer sends, the
 * views the signer, the indexer and reconciliation read, its two events, and its errors, so a
 * refusal reads as `OverDailyReleaseCap` rather than as bytes. Written out by hand, so the service
 * needs no build output at run time; the chain suite checks it against the built contract.
 */

import { parseAbi, type Hex } from 'viem';

export const VAULT_ABI = parseAbi([
  'function release(bytes32 id, address to, uint256 amount)',
  'function settleBurn(bytes32 batchId, uint256 amount)',
  'function released(bytes32 id) view returns (bool)',
  'function burnSettled(bytes32 batchId) view returns (bool)',
  'function paused() view returns (bool)',
  'function token() view returns (address)',
  'function maxPerRelease() view returns (uint256)',
  'function dailyReleaseCap() view returns (uint256)',
  'function dailyBurnCap() view returns (uint256)',
  'function hasRole(bytes32 role, address account) view returns (bool)',
  'function OPERATOR_ROLE() view returns (bytes32)',
  'event Released(bytes32 indexed id, address indexed to, uint256 amount)',
  'event BurnSettled(bytes32 indexed batchId, uint256 amount)',
  'error ZeroAddress()',
  'error ZeroId()',
  'error ZeroAmount()',
  'error ReleaseToVault()',
  'error AlreadyReleased(bytes32 id)',
  'error AlreadySettled(bytes32 batchId)',
  'error OverReleaseMaximum(uint256 amount, uint256 maximum)',
  'error OverDailyReleaseCap(uint256 wouldBe, uint256 cap)',
  'error OverDailyBurnCap(uint256 wouldBe, uint256 cap)',
  'error EnforcedPause()',
  'error AccessControlUnauthorizedAccount(address account, bytes32 neededRole)',
  'error SafeERC20FailedOperation(address token)',
  'error ERC20InsufficientBalance(address sender, uint256 balance, uint256 needed)',
]);

/** The vault's two events, as the indexer asks for them. */
export const VAULT_EVENTS = VAULT_ABI.filter((item) => item.type === 'event');

/** A uuid as the vault keys it: its sixteen bytes, left-padded to thirty-two. */
export function uuidOnChain(id: string): Hex {
  const hex = id.replace(/-/g, '').toLowerCase();
  if (!/^[0-9a-f]{32}$/.test(hex)) throw new Error(`not a uuid: ${id}`);
  return `0x${'0'.repeat(32)}${hex}`;
}

/** The uuid a vault id holds, or null when it is not one of the service's. */
export function uuidFromChain(bytes32: string): string | null {
  const hex = bytes32.toLowerCase().replace(/^0x/, '');
  if (!/^0{32}[0-9a-f]{32}$/.test(hex)) return null;
  const id = hex.slice(32);
  return `${id.slice(0, 8)}-${id.slice(8, 12)}-${id.slice(12, 16)}-${id.slice(16, 20)}-${id.slice(20)}`;
}
