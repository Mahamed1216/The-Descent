/**
 * What the service reads from the chain, and nothing it writes (decision 0047, the Phase 10
 * plan).
 *
 * Two questions, both read-only:
 * - **Did this wallet sign this message?** An ordinary wallet's signature is checked against its
 *   key with no chain at all. A smart-contract wallet is asked on chain (ERC-1271), or checked
 *   before it is even deployed (ERC-6492), which needs a chain to ask.
 * - **What does this wallet hold of the token?** Read at the `safe` block, the newest one whose
 *   batch is already posted to the parent chain, so a balance that a reorganisation could take
 *   back does not count.
 *
 * No key lives here and nothing here can move a token. Sending transactions is the signer's job,
 * in a process of its own (src/chain/signer.ts, decision 0049).
 */

import {
  BaseError,
  createPublicClient,
  defineChain,
  erc20Abi,
  getAddress,
  http,
  verifyMessage,
  type Address,
  type Chain,
  type Hex,
} from 'viem';
import type { Config } from '../config.js';

/** How long one call to the chain may take before it is given up on. */
const RPC_TIMEOUT_MS = 10_000;

/** The chain, connected, with the token's address when it is deployed. */
export interface ChainAccess {
  readonly client: ReturnType<typeof createPublicClient>;
  readonly token: Address | null;
}

/**
 * A failure as one line for a log or a withdrawal's last error. A viem error gives only its short
 * message: its full text names the RPC address, and a provider's address often carries its key.
 */
export function chainError(error: unknown): string {
  const text =
    error instanceof BaseError
      ? `${error.name}: ${error.shortMessage}`
      : error instanceof Error
        ? `${error.name}: ${error.message}`
        : String(error);
  return text.replace(/\s+/g, ' ').slice(0, 300);
}

/** The chain as viem describes it: its id and where it answers. */
export function chainNamed(chainId: number, rpcUrl: string): Chain {
  return defineChain({
    id: chainId,
    name: `chain ${chainId}`,
    nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
    rpcUrls: { default: { http: [rpcUrl] } },
  });
}

/**
 * Connects to the configured chain, or null when there is none to read. `pollingMs` is how often
 * a receipt is looked for while one is awaited: viem's four seconds unless a caller, such as the
 * signer or a test against Anvil, wants sooner.
 */
export function connectChain(
  config: Pick<Config, 'chainId' | 'chainRpcUrl' | 'tokenAddress'>,
  options: { readonly pollingMs?: number } = {},
): ChainAccess | null {
  if (config.chainRpcUrl === null) return null;
  return {
    client: createPublicClient({
      chain: chainNamed(config.chainId, config.chainRpcUrl),
      transport: http(config.chainRpcUrl, { timeout: RPC_TIMEOUT_MS, retryCount: 2 }),
      ...(options.pollingMs === undefined ? {} : { pollingInterval: options.pollingMs }),
    }),
    token: config.tokenAddress === null ? null : getAddress(config.tokenAddress),
  };
}

/**
 * Whether `signature` is `address`'s signature of `message`. With no chain only an ordinary
 * wallet can be checked, and a smart-contract wallet's signature is refused rather than guessed
 * at. Anything malformed is a refusal, never an error a caller has to remember to catch.
 */
export async function signedBy(
  chain: ChainAccess | null,
  address: Address,
  message: string,
  signature: Hex,
): Promise<boolean> {
  try {
    return chain === null
      ? await verifyMessage({ address, message, signature })
      : await chain.client.verifyMessage({ address, message, signature });
  } catch {
    return false;
  }
}

/** What `address` holds of the token at the `safe` block, in base units, or null when there is
 *  no chain or no token yet to read. */
export async function holdingOf(
  chain: ChainAccess | null,
  address: Address,
): Promise<bigint | null> {
  if (chain === null || chain.token === null) return null;
  return chain.client.readContract({
    address: chain.token,
    abi: erc20Abi,
    functionName: 'balanceOf',
    args: [address],
    blockTag: 'safe',
  });
}
