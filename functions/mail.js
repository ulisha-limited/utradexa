'use strict';

// Notification emails over SMTP (any provider: Gmail/Google Workspace,
// Zoho, Brevo, SendGrid, Mailgun…). Admins set the server in the dashboard:
//   mail_settings/config   { enabled, host, port, secure, user, from_name,
//                            from_email, app_url }   (admins only)
//   mail_settings/secrets  { smtp_password }        (write-only)
// Members can turn emails off: users/{uid}/settings/notifications.email.

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { logger } = require('firebase-functions');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const T = require('./mail_templates');

const SUPER_ADMIN = 'paulelite606@gmail.com';

let cached = { at: 0, cfg: null };

/** SMTP settings, cached for a minute per instance. */
async function loadConfig(db, { fresh = false } = {}) {
  if (!fresh && cached.cfg && Date.now() - cached.at < 60_000) return cached.cfg;
  const [config, secrets] = await Promise.all([
    db.doc('mail_settings/config').get(),
    db.doc('mail_settings/secrets').get(),
  ]);
  const c = config.data() || {};
  const cfg = {
    enabled: c.enabled === true,
    host: String(c.host || '').trim(),
    port: Number(c.port) || 465,
    secure: c.secure !== false,
    user: String(c.user || '').trim(),
    pass: String(secrets.data()?.smtp_password || ''),
    fromName: String(c.from_name || 'U-TRADE').trim(),
    fromEmail: String(c.from_email || '').trim(),
    appUrl: String(c.app_url || T.DEFAULT_APP_URL).trim(),
  };
  cached = { at: Date.now(), cfg };
  return cfg;
}

async function send(cfg, { to, subject, html, text }) {
  const nodemailer = require('nodemailer');
  const transport = nodemailer.createTransport({
    host: cfg.host,
    port: cfg.port,
    secure: cfg.secure,
    auth: { user: cfg.user, pass: cfg.pass },
  });
  return transport.sendMail({
    from: { name: cfg.fromName, address: cfg.fromEmail },
    to,
    subject,
    html,
    text,
  });
}

/** The member's email and name, if they still want email alerts. */
async function recipient(db, uid) {
  const userRef = db.doc(`users/${uid}`);
  const [user, settings] = await Promise.all([
    userRef.get(),
    userRef.collection('settings').doc('notifications').get(),
  ]);
  if (settings.data()?.email === false) return null;
  const email = user.data()?.email;
  if (!T.isEmail(email)) return null;
  return { email, name: user.data()?.full_name || '' };
}

/**
 * Emails [uid] about a new message, at most once per conversation every
 * 30 minutes. Never throws (email must not break push notifications).
 */
async function emailAboutMessage(uid, conversationId, message, senderName, subject) {
  try {
    const db = getFirestore();
    const cfg = await loadConfig(db);
    if (T.configProblems(cfg).length) return;
    const to = await recipient(db, uid);
    if (!to) return;
    const stateRef = db.doc(`users/${uid}/email_state/${conversationId}`);
    const sent = await db.runTransaction(async (tx) => {
      const last = (await tx.get(stateRef)).data()?.last_sent_at?.toDate?.();
      if (!T.shouldEmail(last)) return false;
      tx.set(stateRef, { last_sent_at: FieldValue.serverTimestamp() });
      return true;
    });
    if (!sent) return;
    const mail = T.messageEmail({
      recipientName: to.name,
      senderName,
      kind: message.kind,
      text: message.text,
      subject,
      conversationId,
      appUrl: cfg.appUrl,
    });
    await send(cfg, { to: to.email, ...mail });
    logger.info('Message email sent', { uid, conversationId });
  } catch (e) {
    logger.warn('Message email failed', { uid, conversationId, error: String(e?.message || e).slice(0, 300) });
  }
}

/** Emails a supplier the verification decision. Never throws. */
async function emailVerification(uid, approved, reason) {
  try {
    const db = getFirestore();
    const cfg = await loadConfig(db);
    if (T.configProblems(cfg).length) return;
    const to = await recipient(db, uid);
    if (!to) return;
    await send(cfg, {
      to: to.email,
      ...T.verificationEmail({ recipientName: to.name, approved, reason, appUrl: cfg.appUrl }),
    });
  } catch (e) {
    logger.warn('Verification email failed', { uid, error: String(e?.message || e).slice(0, 300) });
  }
}

/** Admins: send a test email to yourself with the saved settings. */
const sendTestEmail = onCall({ region: 'us-central1' }, async (request) => {
  const uid = request.auth?.uid;
  const email = request.auth?.token?.email;
  if (!uid) throw new HttpsError('unauthenticated', 'Please sign in.');
  const db = getFirestore();
  const isAdmin =
    (email === SUPER_ADMIN && request.auth.token.email_verified === true) ||
    (await db.doc(`admins/${uid}`).get()).exists;
  if (!isAdmin) throw new HttpsError('permission-denied', 'Admins only.');
  if (!T.isEmail(email)) throw new HttpsError('failed-precondition', 'Your account has no email address.');
  const cfg = await loadConfig(db, { fresh: true });
  const problems = T.configProblems({ ...cfg, enabled: true });
  if (problems.length) throw new HttpsError('failed-precondition', problems[0]);
  try {
    const mail = T.messageEmail({
      recipientName: 'U-TRADE admin',
      senderName: 'U-TRADE',
      text: 'This is a test email. Message alerts are working.',
      subject: 'email settings',
      conversationId: 'test',
      appUrl: cfg.appUrl,
    });
    await send(cfg, { to: email, ...mail, subject: 'U-TRADE test email ✔' });
    return { sentTo: email };
  } catch (e) {
    logger.warn('Test email failed', { error: String(e?.message || e).slice(0, 300) });
    throw new HttpsError('unavailable', `The mail server refused: ${String(e?.message || e).slice(0, 160)}`);
  }
});

module.exports = { emailAboutMessage, emailVerification, sendTestEmail };
