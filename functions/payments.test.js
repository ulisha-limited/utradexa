'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const p = require('./payments');

test('priceOf validates plans', () => {
  assert.deepEqual(p.priceOf({ price_amount: 49, currency: 'usd', interval: 'month' }), {
    amount: 49,
    currency: 'USD',
    interval: 'month',
  });
  assert.equal(p.priceOf({ price_amount: 10, currency: 'NGN', interval: 'year' }).interval, 'year');
  assert.throws(() => p.priceOf({ price_amount: 0, currency: 'NGN' }), /no price/);
  assert.throws(() => p.priceOf({ price_amount: 5, currency: '' }), /no currency/);
  assert.throws(() => p.priceOf({ price_amount: 5, currency: 'NGN', is_active: false }), /not available/);
});

test('assertProvider requires a known, enabled provider', () => {
  assert.throws(() => p.assertProvider('stripe', {}), /Unknown/);
  assert.throws(() => p.assertProvider('paystack', { paystack: { enabled: false } }), /not enabled/);
  assert.doesNotThrow(() => p.assertProvider('paystack', { paystack: { enabled: true } }));
});

test('addPeriod handles month ends and years', () => {
  assert.equal(p.addPeriod(new Date('2026-01-31T10:00:00Z'), 'month').toISOString(), '2026-02-28T10:00:00.000Z');
  assert.equal(p.addPeriod(new Date('2026-11-23T00:00:00Z'), 'month').toISOString(), '2026-12-23T00:00:00.000Z');
  assert.equal(p.addPeriod(new Date('2026-12-15T00:00:00Z'), 'month').toISOString(), '2027-01-15T00:00:00.000Z');
  assert.equal(p.addPeriod(new Date('2028-02-29T00:00:00Z'), 'year').toISOString(), '2029-02-28T00:00:00.000Z');
});

test('nextPeriod extends early renewals of the same plan', () => {
  const now = new Date('2026-11-23T00:00:00Z');
  const current = { status: 'active', plan_id: 'pro', current_period_end: '2026-12-01T00:00:00Z' };
  const same = p.nextPeriod({ now, interval: 'month', planId: 'pro', current });
  assert.equal(same.start.toISOString(), '2026-12-01T00:00:00.000Z');
  assert.equal(same.end.toISOString(), '2027-01-01T00:00:00.000Z');
  const upgrade = p.nextPeriod({ now, interval: 'month', planId: 'premium', current });
  assert.equal(upgrade.start.toISOString(), now.toISOString());
  const expired = p.nextPeriod({
    now,
    interval: 'month',
    planId: 'pro',
    current: { ...current, current_period_end: '2026-11-01T00:00:00Z' },
  });
  assert.equal(expired.start.toISOString(), now.toISOString());
});

test('references are unique and provider-safe', () => {
  const r = p.newReference('abcdefghijklmnop', 1700000000000, 'ff00ff00');
  assert.match(r, /^ut_abcdefghij_[a-z0-9]+_ff00ff00$/);
  assert.notEqual(p.newReference('u'), p.newReference('u'));
});

test('Paystack initialize uses minor units and the secret key', () => {
  const req = p.paystackInitializeRequest({
    secretKey: 'sk_test_x',
    email: 'a@b.com',
    amount: 49.5,
    currency: 'NGN',
    reference: 'ref1',
    callbackUrl: 'https://x/cb',
    metadata: { uid: 'u' },
  });
  assert.equal(req.body.amount, 4950);
  assert.equal(req.headers.Authorization, 'Bearer sk_test_x');
  assert.equal(req.body.callback_url, 'https://x/cb');
});

test('Paystack verify parsing', () => {
  const ok = p.parsePaystackVerify({ status: true, data: { status: 'success', amount: 4950, currency: 'ngn', id: 9 } });
  assert.deepEqual(ok, { paid: true, failed: false, amount: 49.5, currency: 'NGN', providerRef: '9' });
  assert.equal(p.parsePaystackVerify({ status: true, data: { status: 'abandoned' } }).failed, true);
  assert.equal(p.parsePaystackVerify({ status: true, data: { status: 'ongoing' } }).paid, false);
});

test('Paystack webhook signature', () => {
  const body = Buffer.from('{"event":"charge.success"}');
  const sig = crypto.createHmac('sha512', 'sk_test_x').update(body).digest('hex');
  assert.ok(p.verifyPaystackSignature(body, sig, 'sk_test_x'));
  assert.ok(!p.verifyPaystackSignature(body, sig, 'sk_test_other'));
  assert.ok(!p.verifyPaystackSignature(body, undefined, 'sk_test_x'));
});

test('Flutterwave initialize, verify and hash', () => {
  const req = p.flutterwaveInitializeRequest({
    secretKey: 'FLWSECK_TEST-x',
    email: 'a@b.com',
    amount: 49,
    currency: 'USD',
    reference: 'ref2',
    metadata: { uid: 'u' },
  });
  assert.equal(req.body.tx_ref, 'ref2');
  assert.equal(req.body.amount, 49);
  const v = p.parseFlutterwaveVerify({ status: 'success', data: { status: 'successful', amount: 49, currency: 'USD', id: 5 } });
  assert.equal(v.paid, true);
  assert.ok(p.verifyFlutterwaveHash('hash123', 'hash123'));
  assert.ok(!p.verifyFlutterwaveHash('nope', 'hash123'));
});

test('webhook references', () => {
  assert.equal(p.webhookReference('paystack', { event: 'charge.success', data: { reference: 'r1' } }), 'r1');
  assert.equal(p.webhookReference('paystack', { event: 'transfer.success', data: { reference: 'r1' } }), null);
  assert.equal(p.webhookReference('flutterwave', { event: 'charge.completed', data: { tx_ref: 'r2' } }), 'r2');
});

test('verified charges must match amount and currency', () => {
  const payment = { amount: 49, currency: 'USD' };
  assert.ok(p.matchesExpected({ paid: true, amount: 49, currency: 'USD' }, payment));
  assert.ok(!p.matchesExpected({ paid: true, amount: 4.9, currency: 'USD' }, payment));
  assert.ok(!p.matchesExpected({ paid: true, amount: 49, currency: 'NGN' }, payment));
  assert.ok(!p.matchesExpected({ paid: false, amount: 49, currency: 'USD' }, payment));
});
