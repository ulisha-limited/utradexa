'use strict';

const { onDocumentCreated, onDocumentUpdated } = require('firebase-functions/v2/firestore');
const { logger } = require('firebase-functions');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { recipientOf, buildNotification, isDeadToken } = require('./notify');
const mail = require('./mail');

initializeApp();
const db = getFirestore();

/**
 * New chat message → in-app notification + push to the recipient's devices.
 *
 * Firestore (nam5) triggers run in us-central1.
 *   users/{uid}/notifications/{id}        in-app notification list
 *   users/{uid}/devices/{id}               FCM tokens registered by the app
 *   users/{uid}/settings/notifications     { messages: false } turns push off
 */
exports.notifyOnMessage = onDocumentCreated(
  { document: 'conversations/{conversationId}/messages/{messageId}', region: 'us-central1' },
  async (event) => {
    const message = event.data?.data();
    if (!message) return;
    const { conversationId, messageId } = event.params;
    const senderId = message.sender_id;
    const recipientId = recipientOf(conversationId, senderId);
    if (!recipientId) {
      logger.warn('Message with no valid recipient', { conversationId, messageId });
      return;
    }

    const conversation = (await db.doc(`conversations/${conversationId}`).get()).data() || {};
    const senderName = (conversation.names || {})[senderId];
    const n = buildNotification(message, senderName, conversation.subject);
    const userRef = db.doc(`users/${recipientId}`);

    // In-app notification, keyed by the message id so retries don't
    // create duplicates.
    await userRef.collection('notifications').doc(messageId).set({
      type: n.type,
      title: n.title,
      body: n.body,
      conversation_id: conversationId,
      sender_id: senderId,
      sender_name: senderName || null,
      read: false,
      created_at: FieldValue.serverTimestamp(),
    });

    // Email (throttled per conversation; members can switch it off).
    await mail.emailAboutMessage(recipientId, conversationId, message, senderName, conversation.subject);

    const settings = (await userRef.collection('settings').doc('notifications').get()).data();
    if (settings && settings.messages === false) return;

    const devices = await userRef.collection('devices').get();
    const tokenDocs = devices.docs.filter((d) => d.get('token'));
    if (tokenDocs.length === 0) return;

    const unread = (
      await userRef.collection('notifications').where('read', '==', false).count().get()
    ).data().count;

    const response = await getMessaging().sendEachForMulticast({
      tokens: tokenDocs.map((d) => d.get('token')),
      notification: { title: n.title, body: n.body },
      data: {
        type: n.type,
        conversation_id: conversationId,
        sender_name: senderName || '',
        notification_id: messageId,
      },
      android: {
        priority: 'high',
        collapseKey: conversationId,
        notification: { tag: conversationId, notificationCount: unread },
      },
      webpush: {
        fcmOptions: {
          link: `/#/chat/${conversationId}?name=${encodeURIComponent(senderName || '')}`,
        },
        notification: { icon: '/icons/Icon-192.png', tag: conversationId },
      },
      apns: { payload: { aps: { badge: unread, sound: 'default' } } },
    });

    // Remove tokens for uninstalled apps or revoked permission.
    const dead = [];
    response.responses.forEach((r, i) => {
      if (!r.success && isDeadToken(r.error?.code)) dead.push(tokenDocs[i].ref);
    });
    await Promise.all(dead.map((ref) => ref.delete()));
    logger.info('Message notification sent', {
      recipientId,
      sent: response.successCount,
      failed: response.failureCount,
      removedTokens: dead.length,
    });
  },
);

// Subscription payments (Paystack, Flutterwave).
const billing = require('./billing');
exports.createCheckout = billing.createCheckout;
exports.verifyPayment = billing.verifyPayment;
exports.paymentWebhook = billing.paymentWebhook;
exports.expireSubscriptions = billing.expireSubscriptions;

// AI drafting (Gemini on Vertex AI).
exports.aiAssist = require('./ai').aiAssist;

/**
 * Deal completed → count it on the supplier's public profile
 * (suppliers/{id}.deals_completed), a trust signal members can't edit.
 */
exports.onDealUpdated = onDocumentUpdated(
  { document: 'deals/{dealId}', region: 'us-central1' },
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after) return;
    if (before.status === 'completed' || after.status !== 'completed') return;
    const supplierRef = db.doc(`suppliers/${after.supplier_id}`);
    if (!(await supplierRef.get()).exists) return;
    await supplierRef.update({
      deals_completed: FieldValue.increment(1),
      last_deal_completed_at: FieldValue.serverTimestamp(),
    });
    logger.info('Deal completed', { dealId: event.params.dealId, supplierId: after.supplier_id });
  },
);

/**
 * Sends an in-app notification and a push to [uid]'s devices (respecting the
 * member's "message alerts" switch for push). [link] is an in-app route.
 */
async function notifyUser(uid, id, { type, title, body, link }) {
  const userRef = db.doc(`users/${uid}`);
  await userRef.collection('notifications').doc(id).set({
    type,
    title,
    body,
    link: link || null,
    read: false,
    created_at: FieldValue.serverTimestamp(),
  });
  const settings = (await userRef.collection('settings').doc('notifications').get()).data();
  if (settings && settings.messages === false) return;
  const devices = await userRef.collection('devices').get();
  const tokenDocs = devices.docs.filter((d) => d.get('token'));
  if (tokenDocs.length === 0) return;
  const response = await getMessaging().sendEachForMulticast({
    tokens: tokenDocs.map((d) => d.get('token')),
    notification: { title, body },
    data: { type, notification_id: id, link: link || '' },
    android: { priority: 'high', notification: { tag: type } },
    webpush: {
      fcmOptions: { link: `/#${link || '/'}` },
      notification: { icon: '/icons/Icon-192.png', tag: type },
    },
    apns: { payload: { aps: { sound: 'default' } } },
  });
  const dead = [];
  response.responses.forEach((r, i) => {
    if (!r.success && isDeadToken(r.error?.code)) dead.push(tokenDocs[i].ref);
  });
  await Promise.all(dead.map((ref) => ref.delete()));
}

/** Verification approved / changes requested → tell the supplier. */
exports.onVerificationReviewed = onDocumentUpdated(
  { document: 'verifications/{uid}', region: 'us-central1' },
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after || before.status === after.status) return;
    if (!['approved', 'rejected'].includes(after.status)) return;
    const { uid } = event.params;
    const approved = after.status === 'approved';
    await notifyUser(uid, `verification-${event.id}`, {
      type: 'verification',
      title: approved ? 'You\'re verified on U-TRADE 🎉' : 'Verification needs changes',
      body: approved
        ? 'Your business is verified. You can now list products.'
        : String(after.rejection_reason || 'Please update your documents and resubmit.').slice(0, 140),
      link: '/verify',
    });
    await mail.emailVerification(uid, approved, after.rejection_reason || '');
    logger.info('Verification reviewed', { uid, status: after.status });
  },
);

// Admin: verify the SMTP settings.
exports.sendTestEmail = mail.sendTestEmail;

/** New review → update the supplier's public rating totals. */
exports.onReviewCreated = onDocumentCreated(
  { document: 'reviews/{dealId}', region: 'us-central1' },
  async (event) => {
    const review = event.data?.data();
    const rating = Number(review?.rating);
    if (!review?.supplier_id || !(rating >= 1 && rating <= 5)) return;
    const ref = db.doc(`suppliers/${review.supplier_id}`);
    if (!(await ref.get()).exists) return;
    await ref.update({
      rating_count: FieldValue.increment(1),
      rating_sum: FieldValue.increment(Math.round(rating)),
    });
  },
);