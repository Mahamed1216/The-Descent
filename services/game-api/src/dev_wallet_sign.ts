/**
 * Plays the sign-in page's part in a local test (decision 0047): a wallet made here, fresh each
 * time and never kept, is given the message for a sign-in code and signs it, as a browser wallet
 * would on the page. The game's own smoke test (game/tools/wallet_smoke.tscn) prints the codes.
 *
 *   npm run dev:wallet-sign -- BCDF-GHJK
 *   npm run dev:wallet-sign -- BCDF-GHJK http://127.0.0.1:8081
 *
 * Local servers only: it refuses any address but this machine's.
 */

import { generatePrivateKey, privateKeyToAccount } from 'viem/accounts';

const [userCode = '', base = 'http://127.0.0.1:8080'] = process.argv.slice(2);

async function post(path: string, payload: object): Promise<Record<string, unknown>> {
  const response = await fetch(`${base}${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(payload),
  });
  const answer = (await response.json()) as Record<string, unknown>;
  if (!response.ok)
    throw new Error(`${path} answered ${response.status}: ${JSON.stringify(answer)}`);
  return answer;
}

async function main(): Promise<void> {
  if (!/^[A-Z]{4}-[A-Z]{4}$/.test(userCode)) {
    throw new Error('Give the code the game shows, such as BCDF-GHJK.');
  }
  const host = new URL(base).hostname;
  if (host !== '127.0.0.1' && host !== 'localhost') {
    throw new Error(`Only a local server: ${base} is not one.`);
  }
  const wallet = privateKeyToAccount(generatePrivateKey());
  const { message } = (await post('/v1/auth/wallet/challenge', {
    user_code: userCode,
    address: wallet.address,
  })) as { message: string };
  await post('/v1/auth/wallet/verify', {
    user_code: userCode,
    message,
    signature: await wallet.signMessage({ message }),
  });
  console.log(`signed ${userCode} with ${wallet.address}`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : error);
  process.exit(1);
});
