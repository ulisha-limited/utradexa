'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { recipientOf, buildNotification, truncate, isDeadToken } = require('./notify');

test('recipient is the other participant', () => {
  assert.equal(recipientOf('a_b', 'a'), 'b');
  assert.equal(recipientOf('a_b', 'b'), 'a');
});

test('invalid conversations have no recipient', () => {
  assert.equal(recipientOf('a_b', 'c'), null);
  assert.equal(recipientOf('a_a', 'a'), null);
  assert.equal(recipientOf('abc', 'abc'), null);
});

test('text message uses the sender as title', () => {
  const n = buildNotification({ kind: 'text', text: 'Hello  there' }, 'Lagos Agro', 'Cashew');
  assert.deepEqual(n, { type: 'message', title: 'Lagos Agro', body: 'Hello there' });
});

test('enquiry summarises product, quantity and destination', () => {
  const n = buildNotification(
    { kind: 'inquiry', text: 'Hi', meta: { Product: 'Cashew', Quantity: '20 MT', Destination: 'Ghana' } },
    'Okafor Foods',
  );
  assert.equal(n.type, 'inquiry');
  assert.equal(n.title, 'New enquiry from Okafor Foods');
  assert.equal(n.body, 'Cashew · 20 MT · to Ghana');
});

test('quotation summarises request and price', () => {
  const n = buildNotification(
    { kind: 'quote', text: 'Grade A', meta: { Request: 'Sesame', Price: 'USD 1,000 / MT' } },
    'Lagos Agro',
  );
  assert.equal(n.title, 'New quotation from Lagos Agro');
  assert.equal(n.body, 'Sesame · USD 1,000 / MT');
});

test('missing sender name falls back', () => {
  assert.equal(buildNotification({ text: 'x' }, undefined).title, 'A U-TRADE member');
});

test('long bodies are truncated', () => {
  const t = truncate('a'.repeat(500));
  assert.equal(t.length, 140);
  assert.ok(t.endsWith('…'));
});

test('dead token codes', () => {
  assert.ok(isDeadToken('messaging/registration-token-not-registered'));
  assert.ok(!isDeadToken('messaging/internal-error'));
});

test('deal and photo notifications', () => {
  const deal = buildNotification(
    { kind: 'deal', text: 'Goods shipped. Ref: MSKU123', meta: { Deal: 'Raw Cashew Nuts' } },
    'Lagos Agro Exports',
  );
  assert.equal(deal.type, 'deal');
  assert.equal(deal.title, 'Deal update from Lagos Agro Exports');
  assert.match(deal.body, /Raw Cashew Nuts · Goods shipped/);
  assert.equal(buildNotification({ kind: 'image', text: 'Photo' }, 'A').body, '📷 Photo');
});
