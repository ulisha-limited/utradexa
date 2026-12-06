'use strict';

// Pure helpers for notification emails (no Firebase or SMTP imports, so
// they're unit-tested in mail_templates.test.js).

const DEFAULT_APP_URL = 'https://utradexa.web.app';

/** Minimum gap between emails about the same conversation. */
const THROTTLE_MINUTES = 30;

function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function clip(text, max) {
  const t = String(text ?? '').replace(/\s+/g, ' ').trim();
  return t.length <= max ? t : `${t.slice(0, max - 1).trimEnd()}…`;
}

/** Whether another email about a conversation may be sent now. */
function shouldEmail(lastSentAt, now = new Date(), throttleMinutes = THROTTLE_MINUTES) {
  if (!lastSentAt) return true;
  const last = lastSentAt instanceof Date ? lastSentAt : new Date(lastSentAt);
  if (Number.isNaN(last.getTime())) return true;
  return now.getTime() - last.getTime() >= throttleMinutes * 60 * 1000;
}

/** A plausible email address (we only send to what members registered). */
function isEmail(value) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(value ?? ''));
}

/** In-app link (the web app uses hash routes). */
function appLink(appUrl, route) {
  const base = String(appUrl || DEFAULT_APP_URL).replace(/\/+$/, '');
  return `${base}/#${route.startsWith('/') ? route : `/${route}`}`;
}

/** Branded HTML wrapper with a single call-to-action button. */
function layout({ heading, intro, quote, ctaLabel, ctaUrl, footer }) {
  const q = quote
    ? `<div style="margin:18px 0;padding:14px 16px;background:#F4F7FB;border-left:4px solid #1769E0;border-radius:8px;color:#142536;font-size:15px;line-height:1.5">${escapeHtml(quote)}</div>`
    : '';
  return `<!doctype html><html><body style="margin:0;background:#F4F7FB;font-family:Segoe UI,Roboto,Arial,sans-serif">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="padding:24px 12px"><tr><td align="center">
<table role="presentation" width="100%" style="max-width:560px;background:#ffffff;border-radius:16px;border:1px solid #E4EAF1">
<tr><td style="padding:22px 28px 8px;font-size:20px;font-weight:800;color:#102A43"><span style="color:#1769E0">U</span><span style="color:#FF8A34">-</span>TRADE</td></tr>
<tr><td style="padding:8px 28px 4px;font-size:19px;font-weight:700;color:#142536">${escapeHtml(heading)}</td></tr>
<tr><td style="padding:4px 28px;color:#4A5568;font-size:15px;line-height:1.55">${escapeHtml(intro)}${q}</td></tr>
<tr><td style="padding:8px 28px 26px"><a href="${escapeHtml(ctaUrl)}" style="display:inline-block;background:#1769E0;color:#ffffff;text-decoration:none;font-weight:700;padding:12px 22px;border-radius:10px">${escapeHtml(ctaLabel)}</a></td></tr>
</table>
<p style="max-width:560px;color:#718096;font-size:12px;line-height:1.5;margin:14px auto 0">${escapeHtml(footer)}</p>
</td></tr></table></body></html>`;
}

const FOOTER =
  'You received this because you have an account on U-TRADE. Turn email alerts off any time in the app under Notifications.';

/**
 * Email for a new chat message.
 * @param {{recipientName?: string, senderName?: string, kind?: string,
 *   text?: string, subject?: string, conversationId: string, appUrl?: string}} m
 */
function messageEmail(m) {
  const sender = clip(m.senderName || 'A U-TRADE member', 60);
  const about = m.subject ? ` about ${clip(m.subject, 60)}` : '';
  const kind = m.kind || 'text';
  const verb = {
    inquiry: 'sent you an enquiry',
    quote: 'sent you a quotation',
    deal: 'updated your deal',
    image: 'sent you a photo',
  }[kind] || 'sent you a message';
  const preview = kind === 'image' && (!m.text || m.text === 'Photo') ? '📷 Photo' : clip(m.text, 300);
  const url = appLink(
    m.appUrl,
    `/chat/${m.conversationId}?name=${encodeURIComponent(m.senderName || '')}`,
  );
  const hello = m.recipientName ? `Hi ${clip(m.recipientName, 40)}, ` : '';
  const subject = `${sender} ${verb}${about}`;
  const intro = `${hello}${sender} ${verb}${about} on U-TRADE.`;
  return {
    subject: clip(subject, 120),
    text: `${intro}\n\n"${preview}"\n\nReply on U-TRADE: ${url}\n\n${FOOTER}`,
    html: layout({ heading: subject, intro, quote: preview, ctaLabel: 'Reply on U-TRADE', ctaUrl: url, footer: FOOTER }),
  };
}

/** Email when a supplier's verification is decided. */
function verificationEmail({ recipientName, approved, reason, appUrl }) {
  const url = appLink(appUrl, approved ? '/product/new' : '/verify');
  const hello = recipientName ? `Hi ${clip(recipientName, 40)}, ` : '';
  const heading = approved ? 'Your business is verified 🎉' : 'Your verification needs changes';
  const intro = approved
    ? `${hello}U-TRADE has verified your business. Your company now shows the Verified badge and you can list products.`
    : `${hello}we couldn't verify your business yet. Please update your details and submit again.`;
  return {
    subject: heading,
    text: `${intro}${reason ? `\n\nReviewer's note: ${reason}` : ''}\n\n${url}\n\n${FOOTER}`,
    html: layout({
      heading,
      intro,
      quote: approved ? '' : clip(reason || '', 300),
      ctaLabel: approved ? 'List a product' : 'Update & resubmit',
      ctaUrl: url,
      footer: FOOTER,
    }),
  };
}

/** Validates SMTP settings; returns a list of problems. */
function configProblems(cfg) {
  const p = [];
  if (!cfg || !cfg.enabled) p.push('Email notifications are switched off.');
  if (!cfg?.host) p.push('SMTP host is missing.');
  if (!(Number(cfg?.port) > 0)) p.push('SMTP port is missing.');
  if (!cfg?.user) p.push('SMTP username is missing.');
  if (!cfg?.pass) p.push('SMTP password is missing.');
  if (!isEmail(cfg?.fromEmail)) p.push('Sender email address is missing or invalid.');
  return p;
}

module.exports = {
  DEFAULT_APP_URL,
  THROTTLE_MINUTES,
  escapeHtml,
  shouldEmail,
  isEmail,
  appLink,
  messageEmail,
  verificationEmail,
  configProblems,
};
