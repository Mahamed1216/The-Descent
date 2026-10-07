// The withdrawal page (decision 0049). Plain script, no library and nothing loaded from anywhere
// else, like the sign-in page beside it. It shows the withdrawal the game asked for, has the
// linked wallet sign exactly that as typed data, and hands the signature back. It never sees a
// key, and it cannot change the amount or the destination: the server wrote both, and a signature
// over anything else is refused.
'use strict';

(() => {
  const CODE = /^[A-Z]{4}-[A-Z]{4}$/;

  /** What each refusal means to the player reading this page. */
  const WORDS = {
    no_such_withdrawal:
      'That code is not a withdrawal the game is waiting on. Check it, or ask again in the game.',
    expired: 'That withdrawal ran out of time. Ask again in the game.',
    not_awaiting_signature:
      'That withdrawal is already signed, or a newer one replaced it. Go back to the game.',
    wallet_changed: 'The wallet linked to your account changed. Ask again in the game.',
    wallet_on_hold:
      'Your wallet was linked recently, so withdrawals wait 72 hours. The game shows when they open.',
    bad_signature:
      'That signature is not from your linked wallet. Choose the wallet that holds it and try again.',
    withdrawals_paused:
      'Withdrawals are paused while the books are checked. Your coin is safe in the game.',
    no_vault: 'Withdrawals are not open on this server.',
    over_daily_limit: 'That would pass your daily limit. Try a smaller amount, or tomorrow.',
    over_global_limit: "Withdrawals have reached today's limit for everyone. Try again tomorrow.",
    insufficient_funds: 'Your account no longer holds that much. Ask again in the game.',
    declined: 'You declined in your wallet. Nothing was signed.',
    no_account: 'Your wallet gave no account to sign with.',
    wrong_account:
      'Your wallet offered a different account. Switch it to the linked wallet shown above, then try again.',
    wrong_chain:
      'Your wallet is on another network and could not switch. Add the network to your wallet, then try again.',
    rate_limited: 'Too many tries from here just now. Wait a minute, then try again.',
  };

  const element = (id) => document.getElementById(id);
  const wallets = new Map();
  let challenge = null;
  let userCode = null;
  let busy = false;
  let done = false;

  function say(text, kind) {
    const status = element('status');
    status.textContent = text;
    status.className = kind || '';
  }

  function refusal(codeName, status) {
    const error = new Error(codeName);
    error.refusal = codeName;
    error.status = status;
    return error;
  }

  function explain(error) {
    if (error && error.code === 4001) say(WORDS.declined, 'bad');
    else if (error && error.refusal && WORDS[error.refusal]) say(WORDS[error.refusal], 'bad');
    else say('Something went wrong talking to your wallet or the game. Try again in a moment.', 'bad');
  }

  async function post(path, payload) {
    const response = await fetch(path, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(payload),
      credentials: 'omit',
      cache: 'no-store',
    });
    let answer = {};
    try {
      answer = await response.json();
    } catch {
      answer = {};
    }
    if (!response.ok) {
      const named = typeof answer.error === 'string' && WORDS[answer.error] ? answer.error : null;
      throw refusal(named || (response.status === 429 ? 'rate_limited' : 'unknown'), response.status);
    }
    return answer;
  }

  function render() {
    const list = element('wallets');
    list.replaceChildren();
    for (const entry of wallets.values()) {
      const button = document.createElement('button');
      button.type = 'button';
      button.disabled = busy || done || challenge === null;
      const icon = String(entry.info.icon || '');
      // A wallet announces its icon as a data URL; anything else is not drawn.
      if (icon.startsWith('data:image/')) {
        const image = document.createElement('img');
        image.src = icon;
        image.alt = '';
        button.append(image);
      }
      button.append(document.createTextNode(String(entry.info.name || 'Wallet')));
      button.addEventListener('click', () => signWith(entry));
      list.append(button);
    }
    element('no-wallet').hidden = wallets.size > 0;
    element('wallets-section').hidden = challenge === null || done;
  }

  function setBusy(value) {
    busy = value;
    render();
  }

  /** Fetches what the wallet is to sign, and shows the amount and the wallet it goes to. */
  async function load(code) {
    userCode = code;
    challenge = null;
    element('details-section').hidden = true;
    render();
    try {
      challenge = await post('/v1/wallet/withdrawals/challenge', { user_code: code });
      element('amount').textContent = `${challenge.tokens} tokens`;
      element('wallet').textContent = challenge.wallet;
      element('details-section').hidden = false;
      say('');
    } catch (error) {
      explain(error);
    }
    render();
  }

  function showCode() {
    const given = (new URLSearchParams(window.location.search).get('code') || '').toUpperCase();
    if (CODE.test(given)) {
      element('code').textContent = given;
      element('code-section').hidden = false;
      load(given);
      return;
    }
    element('enter-section').hidden = false;
    element('code-input').addEventListener('input', () => {
      const typed = element('code-input').value.trim().toUpperCase();
      if (CODE.test(typed) && typed !== userCode) load(typed);
    });
  }

  /** Puts the wallet on the withdrawal's chain, which a wallet insists on before signing for it. */
  async function onTheChain(provider, chainId) {
    const wanted = `0x${Number(chainId).toString(16)}`;
    const current = String(await provider.request({ method: 'eth_chainId' })).toLowerCase();
    if (current === wanted) return;
    try {
      await provider.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: wanted }] });
    } catch (error) {
      if (error && error.code === 4001) throw error;
      throw refusal('wrong_chain', 0);
    }
  }

  async function signWith(entry) {
    if (challenge === null || userCode === null) return;
    setBusy(true);
    try {
      say('Asking your wallet for the linked account…');
      const accounts = await entry.provider.request({ method: 'eth_requestAccounts' });
      if (!Array.isArray(accounts) || accounts.length === 0) throw refusal('no_account', 0);
      const linked = challenge.wallet.toLowerCase();
      const account = accounts.find((offered) => String(offered).toLowerCase() === linked);
      if (account === undefined) throw refusal('wrong_account', 0);

      await onTheChain(entry.provider, challenge.typed_data.domain.chainId);
      say('Sign the withdrawal in your wallet. It costs nothing.');
      const signature = await entry.provider.request({
        method: 'eth_signTypedData_v4',
        params: [account, JSON.stringify(challenge.typed_data)],
      });
      const result = await post('/v1/wallet/withdrawals/verify', { user_code: userCode, signature });
      done = true;
      say(
        result.status === 'review'
          ? 'Signed. A person looks at large withdrawals, and those from new accounts, before they go. The game shows when it is sent.'
          : 'Signed. Go back to the game: it shows the withdrawal on its way, and when it arrives.',
        'good',
      );
    } catch (error) {
      explain(error);
    } finally {
      setBusy(false);
    }
  }

  // Wallets that follow EIP-6963 announce themselves when asked, and may arrive at any time.
  window.addEventListener('eip6963:announceProvider', (event) => {
    const detail = event.detail || {};
    if (!detail.info || !detail.provider || wallets.has(detail.info.uuid)) return;
    wallets.set(detail.info.uuid, { info: detail.info, provider: detail.provider });
    render();
  });

  showCode();
  window.dispatchEvent(new Event('eip6963:requestProvider'));
  // An older wallet only puts itself at window.ethereum.
  window.setTimeout(() => {
    if (wallets.size === 0 && window.ethereum && typeof window.ethereum.request === 'function') {
      wallets.set('injected', { info: { name: 'Browser wallet', icon: '' }, provider: window.ethereum });
    }
    render();
  }, 600);
})();
