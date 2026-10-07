/**
 * A local Anvil chain for the chain suite, and the game's own contracts deployed to it.
 *
 * Deployments are paid for and signed by Anvil's first unlocked account, so no key appears here
 * or anywhere in the suite. The contracts come from `contracts/out`, built by `forge build`.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  createPublicClient,
  createTestClient,
  createWalletClient,
  defineChain,
  http,
  type Abi,
  type Address,
  type Hex,
} from 'viem';

/** Where Anvil answers, from CHAIN_TEST_RPC. */
export const RPC = process.env['CHAIN_TEST_RPC'] ?? 'http://127.0.0.1:8545';

const CONTRACTS_OUT = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  '..',
  '..',
  'contracts',
  'out',
);

export const anvil = defineChain({
  id: 31_337,
  name: 'Anvil',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [RPC] } },
});

// Anvil mines at once, so receipts are looked for every tenth of a second, not every four.
export const reader = createPublicClient({
  chain: anvil,
  transport: http(RPC),
  pollingInterval: 100,
});
const writer = createWalletClient({ chain: anvil, transport: http(RPC) });
const tester = createTestClient({ chain: anvil, mode: 'anvil', transport: http(RPC) });

/** A contract's interface and bytecode, as `forge build` left them. */
export function artifact(name: string): { abi: Abi; bytecode: Hex } {
  const path = join(CONTRACTS_OUT, `${name}.sol`, `${name}.json`);
  let json: { abi: Abi; bytecode: { object: Hex } };
  try {
    json = JSON.parse(readFileSync(path, 'utf8')) as typeof json;
  } catch {
    throw new Error(`No ${name} at ${path}. Run forge build in contracts/ first.`);
  }
  return { abi: json.abi, bytecode: json.bytecode.object };
}

/** Anvil's first account, which pays for and signs every deployment. */
export async function payer(): Promise<Address> {
  const [first] = await writer.getAddresses();
  if (first === undefined) throw new Error('Anvil offered no unlocked account.');
  return first;
}

/** Deploys `name` with `args` and waits for it to be mined. */
export async function deploy(name: string, args: readonly unknown[]): Promise<Address> {
  const { abi, bytecode } = artifact(name);
  const hash = await writer.deployContract({ abi, bytecode, args, account: await payer() });
  const receipt = await reader.waitForTransactionReceipt({ hash });
  if (receipt.contractAddress === null || receipt.contractAddress === undefined) {
    throw new Error(`${name} was not deployed`);
  }
  return receipt.contractAddress;
}

/** Calls `functionName` on a deployed contract as Anvil's first account, and waits for it. */
export async function send(
  address: Address,
  name: string,
  functionName: string,
  args: readonly unknown[],
): Promise<void> {
  await sendAs(await payer(), address, name, functionName, args);
}

/** Calls `functionName` as one of Anvil's unlocked accounts, which Anvil signs for. */
export async function sendAs(
  account: Address,
  address: Address,
  name: string,
  functionName: string,
  args: readonly unknown[],
): Promise<void> {
  const hash = await writer.writeContract({
    address,
    abi: artifact(name).abi,
    functionName,
    args,
    account,
  });
  await reader.waitForTransactionReceipt({ hash });
}

/** Reads `functionName` from a deployed contract. */
export async function read(
  address: Address,
  name: string,
  functionName: string,
  args: readonly unknown[] = [],
): Promise<unknown> {
  return reader.readContract({ address, abi: artifact(name).abi, functionName, args });
}

/** Anvil's unlocked accounts: the first pays, the others play. */
export async function accounts(): Promise<readonly Address[]> {
  return writer.getAddresses();
}

/** Remembers the chain as it is, to go back to with `rewind`. */
export async function remember(): Promise<Hex> {
  return tester.snapshot();
}

/** Throws away every block since `remember`, as a reorganisation would. */
export async function rewind(id: Hex): Promise<void> {
  await tester.revert({ id });
}

/** Mines `blocks` empty blocks. */
export async function mine(blocks: number): Promise<void> {
  await tester.mine({ blocks });
}

/** Moves Anvil's clock on by `seconds`, and mines a block at the new time. */
export async function later(seconds: number): Promise<void> {
  await tester.increaseTime({ seconds });
  await mine(1);
}

/**
 * Fails early, and says why, unless Anvil is running on chain 31337 with one-slot epochs, so its
 * `safe` block is the one before the newest: the suite's holding tests rely on that.
 */
export async function requireAnvil(): Promise<void> {
  let chainId: number;
  try {
    chainId = await reader.getChainId();
  } catch {
    throw new Error(`No chain answered at ${RPC}. Start Anvil with --slots-in-an-epoch 1.`);
  }
  if (chainId !== 31_337) throw new Error(`The chain at ${RPC} is ${chainId}, not Anvil.`);
  await mine(2);
  const latest = await reader.getBlockNumber();
  const safe = (await reader.getBlock({ blockTag: 'safe' })).number;
  if (safe !== latest - 1n) {
    throw new Error('Anvil must run with --slots-in-an-epoch 1, so its safe block trails by one.');
  }
}
