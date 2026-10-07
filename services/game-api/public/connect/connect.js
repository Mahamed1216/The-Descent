// The wallet sign-in page (decision 0047). Plain script, no library and nothing loaded from
// anywhere else: it finds the browser's wallets, asks this service for the message one of them is
// to sign, has the wallet sign it, and hands the signature back. It never sees a key, and nothing
// it can call hands out a session; only the game, holding its own device code, collects one.
'use strict';

(() => {
  const CODE = /^[A-Z]{4}-[A-Z]{4}$/;

  /** What each refusal means to the player reading this page. */
  const WORDS = {
    no_such_sign_in: 'That code is not one the game is waiting on. Check it, or start again in the game.',
    expired: 'That sign-in ran out of time. Start again in the game.',
    refused: 'That sign-in was stopped. Start again in the game.',
    too_many_tries: 'Too many tries for that code. Start again in the game.',
    already_signed: 'A wallet has already signed for that code. Go back to the game.',
    already_finished: 'That sign-in is already finished.',
    not_challenged: 'Choose your wallet again to be given a fresh message.',
    bad_address: 'That wallet did not give an address this page can use.',
    bad_signature: 'That signature is not from the wallet that was asked. Try again.',
    wrong_domain: 'The wallet signed a message for another site. Try again.',
    wrong_chain: 'The wallet signed a message for another chain. Try again.',
    wrong_nonce: 'That message is an old one. Choose your wallet again.',
    wrong_address: 'The wallet that signed is not the one that was asked. Try again.',
    not_the_message: 'The wallet signed something other than the message it was given. Try again.',
    declined: 'You declined in your wallet. Nothing was signed.',
    no_account: 'Your wallet gave no account to sign with.',
    rate_limited: 'Too many tries from here just now. Wait a minute, then try again.',
  };

  const element = (id) => document.getElementById(id);
  const wallets = new Map();
  let busy = false;

  function say(text, kind) {
    const status = element('status');
    status.textContent = text;
    status.className = kind || '';
  }

  function code() {
    const fromPage = element('code').textContent;
    if (CODE.test(fromPage)) return fromPage;
    const typed = element('code-input').value.trim().toUpperCase();
    return CODE.test(typed) ? typed : null;
  }

  function showCode() {
    const given = (new URLSearchParams(window.location.search).get('code') || '').toUpperCase();
    if (CODE.test(given)) {
      element('code').textContent = given;
      element('code-section').hidden = false;
    } else {
      element('enter-section').hidden = false;
    }
  }

  function render() {
    const list = element('wallets');
    list.replaceChildren();
    for (const entry of wallets.values()) {
      const button = document.createElement('button');
      button.type = 'button';
      button.disabled = busy;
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
  }

  function refusal(codeName, status) {
    const error = new Error(codeName);
    error.refusal = codeName;
    error.status = status;
    return error;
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

  function hex(text) {
    let out = '0x';
    for (const byte of new TextEncoder().encode(text)) out += byte.toString(16).padStart(2, '0');
    return out;
  }

  function setBusy(value) {
    busy = value;
    render();
  }

  async function signWith(entry) {
    const userCode = code();
    if (userCode === null) {
      say('Type the eight letters your game is showing, as ABCD-EFGH.', 'bad');
      return;
    }
    setBusy(true);
    try {
      say('Asking your wallet which account to sign with…');
      const accounts = await entry.provider.request({ method: 'eth_requestAccounts' });
      const address = Array.isArray(accounts) ? accounts[0] : null;
      if (typeof address !== 'string') throw refusal('no_account', 0);

      const challenge = await post('/v1/auth/wallet/challenge', { user_code: userCode, address });
      element('message').textContent = challenge.message;
      element('message-section').hidden = false;
      say('Sign the message in your wallet. It costs nothing and moves no tokens.');

      const signature = await entry.provider.request({
        method: 'personal_sign',
        params: [hex(challenge.message), address],
      });
      const result = await post('/v1/auth/wallet/verify', {
        user_code: userCode,
        message: challenge.message,
        signature,
      });
      say(
        result.linking
          ? 'Signed. Go back to the game: it shows the wallet that signed, and links it to your account once you confirm it is yours.'
          : 'Signed. Go back to the game: it shows the wallet that signed, and signs you in once you confirm it is yours.',
        'good',
      );
    } catch (error) {
      if (error && error.code === 4001) say(WORDS.declined, 'bad');
      else if (error && error.refusal && WORDS[error.refusal]) say(WORDS[error.refusal], 'bad');
      else say('Something went wrong talking to your wallet or the game. Try again in a moment.', 'bad');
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
