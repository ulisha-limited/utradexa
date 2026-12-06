'use strict';

// Pure helpers for message notifications (no Firebase imports, unit-tested
// in notify.test.js).

const MAX_BODY = 140;

/** Conversation ids are the two participant uids, sorted, joined by "_". */
function recipientOf(conversationId, senderId) {
  const ids = String(conversationId).split('_');
  if (ids.length !== 2 || !ids.includes(senderId) || ids[0] === ids[1]) {
    return null;
  }
  return ids[0] === senderId ? ids[1] : ids[0];
}

function truncate(text, max = MAX_BODY) {
  const t = String(text ?? '').replace(/\s+/g, ' ').trim();
  return t.length <= max ? t : `${t.slice(0, max - 1).trimEnd()}…`;
}

/**
 * Builds the notification for a new chat message.
 * @param {{kind?: string, text?: string, meta?: Record<string,string>}} message
 * @param {string} senderName
 * @param {string|undefined} subject  Conversation subject (product / request)
 */
function buildNotification(message, senderName, subject) {
  const name = truncate(senderName || 'A U-TRADE member', 60);
  const kind = message.kind || 'text';
  const meta = message.meta || {};
  let title;
  let body;
  if (kind === 'inquiry') {
    title = `New enquiry from ${name}`;
    body =
      [meta.Product || subject, meta.Quantity, meta.Destination && `to ${meta.Destination}`]
        .filter(Boolean)
        .join(' · ') || truncate(message.text);
  } else if (kind === 'quote') {
    title = `New quotation from ${name}`;
    body =
      [meta.Request || subject, meta.Price].filter(Boolean).join(' · ') ||
      truncate(message.text);
  } else if (kind === 'deal') {
    title = `Deal update from ${name}`;
    body = [meta.Deal || subject, message.text].filter(Boolean).join(' · ');
  } else if (kind === 'image') {
    title = name;
    body = message.text && message.text !== 'Photo' ? `📷 ${message.text}` : '📷 Photo';
  } else {
    title = name;
    body = truncate(message.text);
  }
  return { type: kind === 'text' ? 'message' : kind, title, body: truncate(body) };
}

/** FCM error codes that mean the token will never work again. */
function isDeadToken(code) {
  return [
    'messaging/registration-token-not-registered',
    'messaging/invalid-registration-token',
    'messaging/invalid-argument',
  ].includes(code);
}

module.exports = { recipientOf, buildNotification, truncate, isDeadToken };
