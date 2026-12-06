'use strict';

// Subscription payments via Paystack and Flutterwave.
//
// Firestore:
//   payment_settings/public    provider switches + public keys (readable by all)
//   payment_settings/secrets   provider secret keys (no client access; Admin SDK only)
//   payments/{reference}       one document per checkout attempt
//   subscriptions/{uid}        the member's current paid period
//
// A plan is only activated after the provider's own verify API confirms the
// charge for the exact amount and currency (never from client claims or
// unverified webhook bodies).

const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { logger } = require('firebase-functions');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const p = require('./payments');

const REGION = 'us-central1';
const db = () => getFirestore();

async function loadSettings() {
  const [pub, sec] = await Promise.all([
    db().doc('payment_settings/public').get(),
    db().doc('payment_settings/secrets').get(),
  ]);
  return { pub: pub.data() || {}, sec: sec.data() || {} };
}

function secretFor(provider, sec) {
  const key = provider === 'paystack' ? sec.paystack_secret_key : sec.flutterwave_secret_key;
  if (!key) throw new HttpsError('failed-precondition', `${provider} is not configured yet.`);
  return key;
}

async function callProvider(req) {
  const res = await fetch(req.url, {
    method: req.method,
    headers: req.headers,
    body: req.body ? JSON.stringify(req.body) : undefined,
    signal: AbortSignal.timeout(20000),
  });
  let json = {};
  try {
    json = await res.json();
  } catch (_) {
    // fall through with empty json
  }
  if (!res.ok) {
    // ("message" is reserved by the logger, so the provider's reason goes in "error".)
    logger.warn('Payment provider error', { url: req.url.split('?')[0], status: res.status, error: json?.message });
    throw new HttpsError('unavailable', json?.message || `Payment provider error (${res.status}).`);
  }
  return json;
}

function toHttps(error) {
  if (error instanceof HttpsError) return error;
  if (error instanceof p.PaymentError) return new HttpsError(error.code, error.message);
  logger.error('Payment failure', error);
  return new HttpsError('internal', 'Payment could not be processed. Please try again.');
}

const fmtDate = (d) =>
  d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

/** Verifies a payment with its provider and activates the plan if paid. */
async function verifyAndActivate(reference) {
  const payRef = db().doc(`payments/${reference}`);
  const paySnap = await payRef.get();
  if (!paySnap.exists) throw new HttpsError('not-found', 'Payment not found.');
  const payment = paySnap.data();
  if (payment.status === 'success') {
    return { status: 'success', plan_id: payment.plan_id, period_end: payment.period_end?.toDate?.().toISOString() };
  }

  const { sec } = await loadSettings();
  const secretKey = secretFor(payment.provider, sec);
  const result =
    payment.provider === 'paystack'
      ? p.parsePaystackVerify(await callProvider(p.paystackVerifyRequest({ secretKey, reference })))
      : p.parseFlutterwaveVerify(await callProvider(p.flutterwaveVerifyRequest({ secretKey, reference })));

  if (!p.matchesExpected(result, payment)) {
    if (result.failed) {
      await payRef.update({ status: 'failed', updated_at: FieldValue.serverTimestamp() });
      return { status: 'failed' };
    }
    if (result.paid) {
      // Paid, but not what we charged for: never activate; flag for review.
      await payRef.update({
        status: 'review',
        review_reason: `Paid ${result.amount} ${result.currency}`,
        updated_at: FieldValue.serverTimestamp(),
      });
      logger.error('Payment amount mismatch', { reference, result });
      return { status: 'review' };
    }
    return { status: 'pending' };
  }

  const now = new Date();
  const outcome = await db().runTransaction(async (tx) => {
    const fresh = await tx.get(payRef);
    if (fresh.get('status') === 'success') return { already: true, data: fresh.data() };
    const uid = payment.uid;
    const subRef = db().doc(`subscriptions/${uid}`);
    const supplierRef = db().doc(`suppliers/${uid}`);
    const [subSnap, supplierSnap] = await Promise.all([tx.get(subRef), tx.get(supplierRef)]);
    const sub = subSnap.data();
    const current = sub
      ? { ...sub, current_period_end: sub.current_period_end?.toDate?.() ?? sub.current_period_end }
      : null;
    const period = p.nextPeriod({ now, interval: payment.interval, planId: payment.plan_id, current });

    tx.update(payRef, {
      status: 'success',
      provider_ref: result.providerRef,
      paid_at: FieldValue.serverTimestamp(),
      period_start: Timestamp.fromDate(period.start),
      period_end: Timestamp.fromDate(period.end),
    });
    tx.set(subRef, {
      plan_id: payment.plan_id,
      plan_name: payment.plan_name,
      status: 'active',
      provider: payment.provider,
      interval: payment.interval,
      current_period_start: Timestamp.fromDate(period.start),
      current_period_end: Timestamp.fromDate(period.end),
      last_payment_ref: reference,
      reminder_sent: false,
      updated_at: FieldValue.serverTimestamp(),
    });
    tx.update(db().doc(`users/${uid}`), { plan_id: payment.plan_id });
    if (supplierSnap.exists) tx.update(supplierRef, { plan_id: payment.plan_id });
    return { already: false, period };
  });

  if (!outcome.already) {
    await db()
      .doc(`users/${payment.uid}/notifications/${reference}`)
      .set({
        type: 'payment',
        title: 'Payment received',
        body: `Your ${payment.plan_name} plan is active until ${fmtDate(outcome.period.end)}.`,
        read: false,
        created_at: FieldValue.serverTimestamp(),
      });
    logger.info('Subscription activated', { uid: payment.uid, plan: payment.plan_id, reference });
  }
  const end = outcome.already ? outcome.data.period_end?.toDate?.() : outcome.period.end;
  return { status: 'success', plan_id: payment.plan_id, period_end: end?.toISOString() };
}

/** Starts a checkout. Returns {url, reference} for the provider's hosted page. */
exports.createCheckout = onCall({ region: REGION }, async (request) => {
  try {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to subscribe.');
    const { planId, provider, returnUrl } = request.data || {};
    if (typeof planId !== 'string' || typeof provider !== 'string') {
      throw new HttpsError('invalid-argument', 'Choose a plan and payment method.');
    }

    const [{ pub, sec }, planSnap, userSnap] = await Promise.all([
      loadSettings(),
      db().doc(`plans/${planId}`).get(),
      db().doc(`users/${uid}`).get(),
    ]);
    p.assertProvider(provider, pub);
    if (!planSnap.exists) throw new HttpsError('not-found', 'Plan not found.');
    const plan = planSnap.data();
    const price = p.priceOf(plan);
    if (!(p.SUPPORTED_CURRENCIES[provider] || []).includes(price.currency)) {
      throw new HttpsError('failed-precondition', `${provider} doesn't support ${price.currency}.`);
    }
    const user = userSnap.data() || {};
    if (user.status === 'suspended') throw new HttpsError('permission-denied', 'Your account is suspended.');
    const email = request.auth.token.email || user.email;
    if (!email) throw new HttpsError('failed-precondition', 'Your account needs an email address.');

    const secretKey = secretFor(provider, sec);
    const reference = p.newReference(uid);
    const callbackUrl =
      typeof returnUrl === 'string' && /^https?:\/\//.test(returnUrl) ? returnUrl : pub.return_url || null;
    const metadata = { uid, plan_id: planId, reference };

    await db().doc(`payments/${reference}`).set({
      uid,
      member_email: email,
      member_name: user.company_name || user.full_name || email,
      plan_id: planId,
      plan_name: plan.name || planId,
      amount: price.amount,
      currency: price.currency,
      interval: price.interval,
      provider,
      status: 'pending',
      test_mode: !!pub[provider]?.test_mode,
      created_at: FieldValue.serverTimestamp(),
    });

    let url;
    if (provider === 'paystack') {
      const json = await callProvider(
        p.paystackInitializeRequest({ secretKey, email, ...price, reference, callbackUrl, metadata }),
      );
      url = json?.data?.authorization_url;
    } else {
      const json = await callProvider(
        p.flutterwaveInitializeRequest({
          secretKey,
          email,
          name: user.full_name,
          ...price,
          reference,
          callbackUrl,
          metadata,
          title: `U-TRADE ${plan.name || ''} plan`.trim(),
        }),
      );
      url = json?.data?.link;
    }
    if (!url) throw new HttpsError('unavailable', 'The payment page could not be created.');
    return { url, reference };
  } catch (error) {
    throw toHttps(error);
  }
});

/** Called by the app after returning from checkout. */
exports.verifyPayment = onCall({ region: REGION }, async (request) => {
  try {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Please sign in.');
    const reference = request.data?.reference;
    if (typeof reference !== 'string' || !reference) {
      throw new HttpsError('invalid-argument', 'Missing payment reference.');
    }
    const snap = await db().doc(`payments/${reference}`).get();
    if (!snap.exists) throw new HttpsError('not-found', 'Payment not found.');
    if (snap.get('uid') !== uid) {
      const isAdmin =
        (request.auth.token.email === 'paulelite606@gmail.com' && request.auth.token.email_verified) ||
        (await db().doc(`admins/${uid}`).get()).exists;
      if (!isAdmin) throw new HttpsError('permission-denied', 'This payment belongs to another account.');
    }
    return await verifyAndActivate(reference);
  } catch (error) {
    throw toHttps(error);
  }
});

/**
 * Provider webhooks. Configure in the provider dashboards:
 *   https://us-central1-utradexa.cloudfunctions.net/paymentWebhook
 * Paystack signs with the secret key; Flutterwave sends the secret hash.
 */
exports.paymentWebhook = onRequest({ region: REGION }, async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).send('Method not allowed');
    return;
  }
  try {
    const { sec } = await loadSettings();
    let provider = null;
    if (req.get('x-paystack-signature')) {
      if (!p.verifyPaystackSignature(req.rawBody, req.get('x-paystack-signature'), sec.paystack_secret_key)) {
        res.status(401).send('Invalid signature');
        return;
      }
      provider = 'paystack';
    } else if (req.get('verif-hash')) {
      if (!p.verifyFlutterwaveHash(req.get('verif-hash'), sec.flutterwave_secret_hash)) {
        res.status(401).send('Invalid hash');
        return;
      }
      provider = 'flutterwave';
    } else {
      res.status(400).send('Unknown sender');
      return;
    }
    const reference = p.webhookReference(provider, req.body);
    if (reference) {
      const exists = (await db().doc(`payments/${reference}`).get()).exists;
      if (exists) await verifyAndActivate(reference);
    }
    res.status(200).send('ok');
  } catch (error) {
    logger.error('Webhook failure', error);
    // 500 makes the provider retry later.
    res.status(500).send('error');
  }
});

/** Daily: remind members 3 days before expiry; downgrade expired plans. */
exports.expireSubscriptions = onSchedule(
  { region: REGION, schedule: 'every day 06:00', timeZone: 'Africa/Lagos' },
  async () => {
    const now = new Date();
    const soon = new Date(now.getTime() + 3 * 24 * 60 * 60 * 1000);
    const active = await db().collection('subscriptions').where('status', '==', 'active').get();
    let expired = 0;
    let reminded = 0;
    for (const doc of active.docs) {
      const uid = doc.id;
      const sub = doc.data();
      const end = sub.current_period_end?.toDate?.();
      if (!end) continue;
      if (end <= now) {
        const batch = db().batch();
        batch.update(doc.ref, { status: 'expired', updated_at: FieldValue.serverTimestamp() });
        const user = await db().doc(`users/${uid}`).get();
        // Only downgrade if an admin hasn't since assigned a different plan.
        if (user.exists && user.get('plan_id') === sub.plan_id) {
          batch.update(user.ref, { plan_id: 'free' });
          const supplier = await db().doc(`suppliers/${uid}`).get();
          if (supplier.exists) batch.update(supplier.ref, { plan_id: 'free' });
        }
        batch.set(db().doc(`users/${uid}/notifications/expired_${doc.get('last_payment_ref')}`), {
          type: 'payment',
          title: `Your ${sub.plan_name || sub.plan_id} plan has ended`,
          body: 'You are now on the Free plan. Renew any time from Profile → Plan.',
          read: false,
          created_at: FieldValue.serverTimestamp(),
        });
        await batch.commit();
        expired++;
      } else if (end <= soon && !sub.reminder_sent) {
        const batch = db().batch();
        batch.update(doc.ref, { reminder_sent: true });
        batch.set(db().doc(`users/${uid}/notifications/renew_${doc.get('last_payment_ref')}`), {
          type: 'payment',
          title: `Your ${sub.plan_name || sub.plan_id} plan ends ${fmtDate(end)}`,
          body: 'Renew now to keep your plan benefits without interruption.',
          read: false,
          created_at: FieldValue.serverTimestamp(),
        });
        await batch.commit();
        reminded++;
      }
    }
    logger.info('Subscription check complete', { checked: active.size, expired, reminded });
  },
);

exports._internal = { verifyAndActivate };
