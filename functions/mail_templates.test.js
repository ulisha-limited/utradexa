'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const M = require('./mail_templates');

test('throttles emails per conversation', () => {
  const now = new Date('2026-12-03T10:00:00Z');
  assert.equal(M.shouldEmail(null, now), true);
  assert.equal(M.shouldEmail(new Date('2026-12-03T09:45:00Z'), now), false);
  assert.equal(M.shouldEmail(new Date('2026-12-03T09:30:00Z'), now), true);
});

test('message email escapes content and links to the chat', () => {
  const e = M.messageEmail({
    recipientName: 'Amara',
    senderName: 'Lagos <Agro>',
    kind: 'inquiry',
    text: 'Price for 60 MT? <script>x</script>',
    subject: 'Cashew',
    conversationId: 'a_b',
  });
  assert.match(e.subject, /Lagos <Agro> sent you an enquiry about Cashew/);
  assert.doesNotMatch(e.html, /<script>/);
  assert.match(e.html, /&lt;script&gt;/);
  assert.match(e.html, /https:\/\/utradexa\.web\.app\/#\/chat\/a_b\?name=Lagos%20%3CAgro%3E/);
  assert.match(e.text, /Reply on U-TRADE/);
});

test('photo messages show a photo preview', () => {
  const e = M.messageEmail({ kind: 'image', text: 'Photo', conversationId: 'a_b' });
  assert.match(e.text, /📷 Photo/);
  assert.match(e.subject, /sent you a photo/);
});

test('verification emails', () => {
  assert.match(M.verificationEmail({ approved: true }).subject, /verified/);
  const r = M.verificationEmail({ approved: false, reason: 'Blurred ID', appUrl: 'https://x.test/' });
  assert.match(r.text, /Blurred ID/);
  assert.match(r.html, /https:\/\/x\.test\/#\/verify/);
});

test('smtp config problems', () => {
  assert.ok(M.configProblems({ enabled: false }).length > 0);
  assert.deepEqual(
    M.configProblems({ enabled: true, host: 'smtp.gmail.com', port: 465, user: 'u', pass: 'p', fromEmail: 'no-reply@x.com' }),
    [],
  );
  assert.ok(M.isEmail('a@b.co'));
  assert.ok(!M.isEmail('nope'));
});
