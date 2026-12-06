'use strict';

// Pure payment helpers (no Firebase imports) — unit-tested in
// payments.test.js. Provider HTTP calls are built here and executed by
// index.js so the request/response mapping can be tested offline.

const crypto = require('node:crypto');

const PROVIDERS = ['paystack', 'flutterwave'];

/** Currencies each provider accepts for U-TRADE plans. */
const SUPPORTED_CURRENCIES = {
  paystack: ['NGN', 'GHS', 'ZAR', 'KES', 'USD'],
  flutterwave: ['NGN', 'GHS', 'KES', 'ZAR', 'UGX', 'TZS', 'RWF', 'XOF', 'XAF', 'USD', 'EUR', 'GBP'],
};

class PaymentError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/** Validates a plan can be bought and returns {amount, currency, interval}. */
function priceOf(plan) {
  const amount = Number(plan?.price_amount);
  const currency = String(plan?.currency || '').toUpperCase();
  const interval = plan?.interval === 'year' ? 'year' : 'month';
  if (!plan || plan.is_active === false) {
    throw new PaymentError('failed-precondition', 'This plan is not available.');
  }
  if (!Number.isFinite(amount) || amount <= 0) {
    throw new PaymentError('failed-precondition', 'This plan has no price set.');
  }
  if (!/^[A-Z]{3}$/.test(currency)) {
    throw new PaymentError('failed-precondition', 'This plan has no currency set.');
  }
  return { amount: Math.round(amount * 100) / 100, currency, interval };
}

function assertProvider(provider, settings) {
  if (!PROVIDERS.includes(provider)) {
    throw new PaymentError('invalid-argument', 'Unknown payment provider.');
  }
  if (!settings?.[provider]?.enabled) {
    throw new PaymentError('failed-precondition', `${provider} payments are not enabled.`);
  }
}

/** Unique, provider-safe reference. */
function newReference(uid, now = Date.now(), random = crypto.randomBytes(4).toString('hex')) {
  return `ut_${String(uid).slice(0, 10)}_${now.toString(36)}_${random}`;
}

/** Adds one billing period, keeping the day of month where possible. */
function addPeriod(start, interval) {
  const months = interval === 'year' ? 12 : 1;
  const d = new Date(start.getTime());
  const day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + months);
  // Clamp to the target month's last day (31 Jan → 28 Feb, 29 Feb → 28 Feb).
  const lastDay = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
  d.setUTCDate(Math.min(day, lastDay));
  return d;
}

/**
 * New period for a successful payment. Renewing the same plan early extends
 * from the current end; switching plan (or after expiry) starts now.
 */
function nextPeriod({ now, interval, planId, current }) {
  const currentEnd = current?.current_period_end ? new Date(current.current_period_end) : null;
  const extend =
    current && current.status === 'active' && current.plan_id === planId && currentEnd && currentEnd > now;
  const start = extend ? currentEnd : now;
  return { start, end: addPeriod(start, interval) };
}

/** Smallest currency unit for Paystack (kobo, pesewas, cents). */
function toMinorUnits(amount) {
  return Math.round(Number(amount) * 100);
}

// ---------------------------------------------------------------- Paystack

function paystackInitializeRequest({ secretKey, email, amount, currency, reference, callbackUrl, metadata }) {
  return {
    url: 'https://api.paystack.co/transaction/initialize',
    method: 'POST',
    headers: { Authorization: `Bearer ${secretKey}`, 'Content-Type': 'application/json' },
    body: {
      email,
      amount: toMinorUnits(amount),
      currency,
      reference,
      ...(callbackUrl ? { callback_url: callbackUrl } : {}),
      metadata,
    },
  };
}

function paystackVerifyRequest({ secretKey, reference }) {
  return {
    url: `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
    method: 'GET',
    headers: { Authorization: `Bearer ${secretKey}` },
  };
}

/** Maps a Paystack verify response to {paid, amount, currency, providerRef}. */
function parsePaystackVerify(json) {
  const d = json?.data || {};
  return {
    paid: json?.status === true && d.status === 'success',
    failed: ['failed', 'abandoned', 'reversed'].includes(d.status),
    amount: Number(d.amount) / 100,
    currency: String(d.currency || '').toUpperCase(),
    providerRef: d.id != null ? String(d.id) : null,
  };
}

/** Paystack signs webhooks with HMAC-SHA512(rawBody, secretKey). */
function verifyPaystackSignature(rawBody, signature, secretKey) {
  if (!signature || !secretKey) return false;
  const expected = crypto.createHmac('sha512', secretKey).update(rawBody).digest('hex');
  return safeEqual(expected, String(signature));
}

// ------------------------------------------------------------- Flutterwave

function flutterwaveInitializeRequest({ secretKey, email, name, amount, currency, reference, callbackUrl, metadata, title }) {
  return {
    url: 'https://api.flutterwave.com/v3/payments',
    method: 'POST',
    headers: { Authorization: `Bearer ${secretKey}`, 'Content-Type': 'application/json' },
    body: {
      tx_ref: reference,
      amount,
      currency,
      redirect_url: callbackUrl || 'https://utradexa.web.app/payment/callback',
      customer: { email, name: name || email },
      meta: metadata,
      customizations: { title: title || 'U-TRADE subscription' },
    },
  };
}

function flutterwaveVerifyRequest({ secretKey, reference }) {
  return {
    url: `https://api.flutterwave.com/v3/transactions/verify_by_reference?tx_ref=${encodeURIComponent(reference)}`,
    method: 'GET',
    headers: { Authorization: `Bearer ${secretKey}` },
  };
}

function parseFlutterwaveVerify(json) {
  const d = json?.data || {};
  return {
    paid: json?.status === 'success' && d.status === 'successful',
    failed: d.status === 'failed' || d.status === 'cancelled',
    amount: Number(d.amount),
    currency: String(d.currency || '').toUpperCase(),
    providerRef: d.id != null ? String(d.id) : null,
  };
}

/** Flutterwave sends the configured secret hash in the `verif-hash` header. */
function verifyFlutterwaveHash(header, secretHash) {
  if (!header || !secretHash) return false;
  return safeEqual(String(header), String(secretHash));
}

/** The payment reference a webhook refers to, per provider. */
function webhookReference(provider, payload) {
  if (provider === 'paystack') {
    return payload?.event === 'charge.success' ? payload?.data?.reference || null : null;
  }
  if (provider === 'flutterwave') {
    const event = payload?.event || payload?.['event.type'];
    const ok = event === 'charge.completed' || event === 'CARD_TRANSACTION';
    return ok ? payload?.data?.tx_ref || payload?.txRef || null : null;
  }
  return null;
}

/** A verified charge must match what we asked for. */
function matchesExpected(result, payment) {
  return (
    result.paid &&
    result.currency === String(payment.currency).toUpperCase() &&
    Math.abs(result.amount - Number(payment.amount)) < 0.01
  );
}

function safeEqual(a, b) {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

module.exports = {
  PROVIDERS,
  SUPPORTED_CURRENCIES,
  PaymentError,
  priceOf,
  assertProvider,
  newReference,
  addPeriod,
  nextPeriod,
  toMinorUnits,
  paystackInitializeRequest,
  paystackVerifyRequest,
  parsePaystackVerify,
  verifyPaystackSignature,
  flutterwaveInitializeRequest,
  flutterwaveVerifyRequest,
  parseFlutterwaveVerify,
  verifyFlutterwaveHash,
  webhookReference,
  matchesExpected,
};
