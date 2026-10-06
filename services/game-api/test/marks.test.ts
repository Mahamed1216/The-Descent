/**
 * What ties accounts to one player, worked out from a request (decision 0044): the part of an
 * address that names a household, the install id the game sends, and the keyed hash either is
 * kept as. No database here; the market's own tests prove the rule end to end.
 */

import { describe, expect, it } from 'vitest';
import { addressOf, installOf, markOf, originOf } from '../src/accounts/marks.js';

describe('the part of an address that names a household', () => {
  it('is the whole of an IPv4 address', () => {
    expect(addressOf('203.0.113.7')).toBe('203.0.113.7');
    expect(addressOf(' 203.0.113.7 ')).toBe('203.0.113.7');
  });

  it('is the IPv4 address inside an IPv4-mapped IPv6 one', () => {
    expect(addressOf('::ffff:203.0.113.7')).toBe('203.0.113.7');
  });

  it('is the first 64 bits of an IPv6 address, however the rest of it changes', () => {
    const household = '2001:0db8:00aa:0001::/64';
    expect(addressOf('2001:db8:aa:1::10')).toBe(household);
    expect(addressOf('2001:DB8:AA:1:dead:beef:1:2')).toBe(household);
    expect(addressOf('2001:db8:aa:2::10')).not.toBe(household);
    expect(addressOf('fe80::1%eth0')).toBe('fe80:0000:0000:0000::/64');
  });

  it('is nothing for a loopback address, or for something that is not an address', () => {
    for (const ip of ['127.0.0.1', '127.8.9.10', '::1', '::ffff:127.0.0.1', '', 'localhost']) {
      expect(addressOf(ip)).toBeNull();
    }
  });
});

describe('the install id the game sends', () => {
  it('is read only when it is 32 hex digits', () => {
    const id = 'ab'.repeat(16);
    expect(installOf({ 'x-install-id': id })).toBe(id);
    expect(installOf({ 'x-install-id': id.toUpperCase() })).toBe(id);
    expect(installOf({ 'x-install-id': [id, 'other'] })).toBe(id);
    for (const bad of ['', 'ab'.repeat(15), 'zz'.repeat(16), `-${'a'.repeat(31)}`]) {
      expect(installOf({ 'x-install-id': bad })).toBeNull();
    }
    expect(installOf({})).toBeNull();
  });
});

describe('a mark', () => {
  it('is a keyed hash that differs by key, by kind and by value', () => {
    const one = markOf('key-one', 'address', '203.0.113.7');
    expect(one).toMatch(/^[0-9a-f]{64}$/);
    expect(markOf('key-one', 'address', '203.0.113.7')).toBe(one);
    expect(markOf('key-two', 'address', '203.0.113.7')).not.toBe(one);
    expect(markOf('key-one', 'install', '203.0.113.7')).not.toBe(one);
    expect(markOf('key-one', 'address', '203.0.113.8')).not.toBe(one);
  });

  it('notes an address only when asked to', () => {
    const request = { headers: { 'x-install-id': 'cd'.repeat(16) }, ip: '198.51.100.4' };
    expect(originOf(request, false)).toEqual({ install: 'cd'.repeat(16), address: null });
    expect(originOf(request, true)).toEqual({ install: 'cd'.repeat(16), address: '198.51.100.4' });
  });
});
