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
 * in a process of its own, milestone 10e.
 */

import {
  createPublicClient,
  defineChain,
  erc20Abi,
  getAddress,
  http,
  verifyMessage,
  type Address,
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

/** Connects to the configured chain, or null when there is none to read. */
export function connectChain(
  config: Pick<Config, 'chainId' | 'chainRpcUrl' | 'tokenAddress'>,
): ChainAccess | null {
  if (config.chainRpcUrl === null) return null;
  const chain = defineChain({
    id: config.chainId,
    name: `chain ${config.chainId}`,
    nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
    rpcUrls: { default: { http: [config.chainRpcUrl] } },
  });
  return {
    client: createPublicClient({
      chain,
      transport: http(config.chainRpcUrl, { timeout: RPC_TIMEOUT_MS, retryCount: 2 }),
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
