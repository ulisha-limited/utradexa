'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const P = require('./ai_prompts');

test('daily limits by plan', () => {
  assert.equal(P.dailyLimit('free'), 10);
  assert.equal(P.dailyLimit('pro'), 50);
  assert.equal(P.dailyLimit('premium'), 200);
  assert.equal(P.dailyLimit('mystery'), 10);
});

test('day key is a UTC date', () => {
  assert.equal(P.dayKey(new Date('2026-11-24T23:30:00Z')), '2026-11-24');
});

test('product prompt includes given facts only', () => {
  const { prompt, schema } = P.productDescriptionPrompt({
    name: 'Raw Cashew Nuts',
    category: 'Agriculture & Food',
    origin: 'Nigeria',
    notes: 'W320, jute bags',
  });
  assert.match(prompt, /Raw Cashew Nuts/);
  assert.match(prompt, /W320, jute bags/);
  assert.doesNotMatch(prompt, /Minimum order/);
  assert.deepEqual(schema.required, ['description']);
  assert.throws(() => P.productDescriptionPrompt({ name: 'x' }), /product name/);
});

test('buying request prompt lists allowed categories', () => {
  const built = P.buyingRequestPrompt({
    text: 'Need 40 tonnes of dried hibiscus delivered to Mexico by March',
    categories: [{ id: 'cat-agriculture-food', name: 'Agriculture & Food' }],
  });
  assert.match(built.prompt, /cat-agriculture-food: Agriculture & Food/);
  assert.ok(built.categoryIds.has('cat-agriculture-food'));
  assert.throws(() => P.buyingRequestPrompt({ text: 'short' }), /Describe/);
});

test('contact details and links are scrubbed', () => {
  const s = P.scrubContacts('Call +234 803 123 4567 or mail sales@acme.com, see https://x.y/z now');
  assert.doesNotMatch(s, /234|@|https/);
});

test('outputs are validated', () => {
  assert.deepEqual(
    P.sanitizeOutput('product_description', '{"description":"High quality cashew nuts for processors."}'),
    { description: 'High quality cashew nuts for processors.' },
  );
  assert.throws(() => P.sanitizeOutput('product_description', '{"description":""}'), /empty/);
  const r = P.sanitizeOutput(
    'buying_request',
    { product_name: 'Hibiscus', quantity: '40 MT', destination_country: 'Mexico', details: 'Dried.', category_id: 'bogus' },
    new Set(['cat-agriculture-food']),
  );
  assert.equal(r.category_id, '', 'unknown categories are dropped');
  assert.equal(r.destination_country, 'Mexico');
});

test('chooses the newest stable flash model', () => {
  assert.equal(
    P.chooseModel([
      'gemini-2.0-flash-001',
      'gemini-2.5-flash',
      'gemini-3-flash-preview',
      'gemini-3-flash',
      'gemini-3-pro',
      'gemini-3-flash-image',
      'gemini-2.5-flash-lite',
    ]),
    'gemini-3-flash',
  );
  assert.equal(P.chooseModel(['gemini-3-flash-preview', 'gemini-2.5-flash']), 'gemini-3-flash-preview');
  assert.equal(P.chooseModel(['text-bison']), null);
});

test('chat reply prompt needs a message from the other side', () => {
  assert.throws(() => P.chatReplyPrompt({ messages: [{ mine: true, text: 'Hello' }] }), /other person/);
  const built = P.chatReplyPrompt({
    role: 'supplier',
    subject: 'Raw Cashew Nuts',
    messages: [{ mine: false, text: 'What is your MOQ?' }],
  });
  assert.match(built.prompt, /I am a supplier/);
  assert.match(built.prompt, /Them: What is your MOQ\?/);
  assert.match(built.prompt, /Raw Cashew Nuts/);
});

test('chat replies are deduplicated, scrubbed and capped at 3', () => {
  const r = P.sanitizeOutput('chat_reply', {
    replies: ['Our MOQ is [quantity].', 'Our MOQ is [quantity].', 'Email me at a@b.com', 'Sure.', 'Fourth one'],
  });
  assert.equal(r.replies.length, 3);
  assert.equal(r.replies[0], 'Our MOQ is [quantity].');
  assert.doesNotMatch(r.replies.join(' '), /@/);
  assert.throws(() => P.sanitizeOutput('chat_reply', { replies: [] }), /empty/);
});

test('translate prompt targets a known language', () => {
  const built = P.translatePrompt({ text: 'Bonjour, quel est votre prix FOB ?', target: 'english' });
  assert.match(built.prompt, /into English/);
  assert.match(built.prompt, /Bonjour/);
  assert.match(P.translatePrompt({ text: 'Hi', target: 'Klingon' }).prompt, /into English/);
  assert.match(P.translatePrompt({ text: 'Hi', target: 'French' }).prompt, /into French/);
  assert.throws(() => P.translatePrompt({ text: '  ' }), /Nothing/);
  assert.deepEqual(
    P.sanitizeOutput('translate', { translation: 'Hello, what is your FOB price?', source_language: 'French' }),
    { translation: 'Hello, what is your FOB price?', source_language: 'French' },
  );
});
