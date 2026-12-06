'use strict';

// Pure helpers for the AI assistant (prompts, limits and output checks).
// No SDK imports, so they're unit-tested in ai_prompts.test.js.

/** Gemini model used through Vertex AI. Override with the AI_MODEL env var. */
const DEFAULT_MODEL = 'gemini-2.5-flash';

const unavailable = new Set();

/** Remembers a model that returned "not found". */
function markUnavailable(name) {
  unavailable.add(name);
}

/**
 * Picks the newest general-purpose Flash model from a list of model ids,
 * e.g. ["gemini-2.0-flash-001", "gemini-3-flash", "gemini-3-pro"] →
 * "gemini-3-flash". Skips image/audio/live/embedding variants and prefers
 * stable (non-preview) releases at the same version.
 */
function chooseModel(names) {
  const skip = /(image|audio|tts|live|embedding|thinking|exp|vision|lite)/i;
  const scored = names
    .filter((n) => /^gemini-[\d.]+-flash/.test(n) && !skip.test(n) && !unavailable.has(n))
    .map((n) => {
      const version = parseFloat(n.match(/^gemini-([\d.]+)/)[1]);
      const preview = /preview/.test(n) ? 1 : 0;
      return { n, version, preview };
    })
    .sort((a, b) => b.version - a.version || a.preview - b.preview || a.n.length - b.n.length);
  return scored[0]?.n ?? null;
}

/** AI drafts per member per day, by plan id. Unknown plans get the Free limit. */
const DAILY_LIMITS = { free: 10, pro: 50, premium: 200 };

function dailyLimit(planId) {
  return DAILY_LIMITS[planId] ?? DAILY_LIMITS.free;
}

/** UTC date key for usage counters, e.g. "2026-11-24". */
function dayKey(now = new Date()) {
  return now.toISOString().slice(0, 10);
}

const SYSTEM = [
  'You help businesses use U-TRADE, a B2B marketplace for global trade.',
  'Write clear, professional, plain-text English for international buyers and suppliers.',
  'Never invent facts: no prices, certifications, test results, capacities or company claims that the user did not give.',
  'Where a detail is useful but unknown, write a short bracketed placeholder such as [specify grade].',
  'Never include contact details, links, or instructions to trade outside U-TRADE.',
].join(' ');

function clean(value, max) {
  return String(value ?? '')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '')
    .trim()
    .slice(0, max);
}

/** Builds the request for a product description draft. */
function productDescriptionPrompt(input) {
  const name = clean(input?.name, 120);
  if (name.length < 2) throw new Error('Enter the product name first.');
  const facts = [
    ['Product', name],
    ['Category', clean(input?.category, 80)],
    ['Origin', clean(input?.origin, 80)],
    ['Unit of trade', clean(input?.unit, 60)],
    ['Minimum order', clean(input?.minOrder, 80)],
    ['Supplier notes', clean(input?.notes, 1500)],
  ].filter(([, v]) => v);
  return {
    prompt:
      'Write a marketplace product description for a supplier listing.\n' +
      'Facts provided by the supplier:\n' +
      facts.map(([k, v]) => `- ${k}: ${v}`).join('\n') +
      '\n\nWrite 90 to 160 words: one opening sentence on what it is and who it suits, ' +
      'then short lines covering specification/grade, packaging, supply and shipping terms. ' +
      'Use placeholders for anything the supplier did not state. No markdown headings.',
    schema: {
      type: 'OBJECT',
      properties: { description: { type: 'STRING' } },
      required: ['description'],
    },
  };
}

/** Builds the request for turning free text into a buying request. */
function buyingRequestPrompt(input) {
  const text = clean(input?.text, 2000);
  if (text.length < 10) throw new Error('Describe what you need in a sentence or two.');
  const categories = Array.isArray(input?.categories) ? input.categories : [];
  const list = categories
    .slice(0, 30)
    .map((c) => `${clean(c?.id, 60)}: ${clean(c?.name, 60)}`)
    .join('\n');
  return {
    prompt:
      'Turn this buyer\'s message into a structured buying request.\n' +
      `Message: """${text}"""\n\n` +
      'Rules: product_name is a short product title. quantity keeps the buyer\'s amount and unit ' +
      '(empty if not given). destination_country is the English name of the country goods should ' +
      'be delivered to (empty if not given). details summarises requirements (quality, packaging, ' +
      'terms, timeline) in 1 to 4 short sentences without inventing anything. category_id must be ' +
      'one of these ids, or empty:\n' + list,
    schema: {
      type: 'OBJECT',
      properties: {
        product_name: { type: 'STRING' },
        quantity: { type: 'STRING' },
        destination_country: { type: 'STRING' },
        details: { type: 'STRING' },
        category_id: { type: 'STRING' },
      },
      required: ['product_name', 'quantity', 'destination_country', 'details', 'category_id'],
    },
    categoryIds: new Set(categories.map((c) => String(c?.id))),
  };
}

/**
 * Builds the request for short reply suggestions in a chat.
 * input: { role: 'buyer'|'supplier', subject?, messages: [{ mine: bool, text }] }
 * (oldest first; only the last 12 are used).
 */
function chatReplyPrompt(input) {
  const messages = (Array.isArray(input?.messages) ? input.messages : [])
    .slice(-12)
    .map((m) => ({ mine: m?.mine === true, text: clean(m?.text, 600) }))
    .filter((m) => m.text);
  if (!messages.some((m) => !m.mine)) {
    throw new Error('Suggestions appear once the other person has written.');
  }
  const role = input?.role === 'supplier' ? 'supplier' : 'buyer';
  const other = role === 'supplier' ? 'buyer' : 'supplier';
  const subject = clean(input?.subject, 120);
  const transcript = messages
    .map((m) => `${m.mine ? 'Me' : 'Them'}: ${m.text}`)
    .join('\n');
  return {
    prompt:
      `I am a ${role} on a B2B marketplace chatting with a ${other}` +
      (subject ? ` about "${subject}"` : '') +
      '.\nConversation so far (oldest first):\n' +
      transcript +
      '\n\nSuggest 3 different replies I could send next to their latest message. ' +
      'Each is 1 or 2 short sentences, polite and businesslike, and moves the deal forward ' +
      '(e.g. confirm details, ask a clarifying question, propose next steps). ' +
      'Do not invent prices, quantities, dates or promises; use a bracketed placeholder ' +
      'such as [price] where needed. Reply in the language they wrote in.',
    schema: {
      type: 'OBJECT',
      properties: { replies: { type: 'ARRAY', items: { type: 'STRING' } } },
      required: ['replies'],
    },
  };
}

const LANGUAGES = [
  'English', 'French', 'Portuguese', 'Spanish', 'Arabic', 'Swahili', 'Hausa',
  'Yoruba', 'Igbo', 'Amharic', 'Chinese', 'Hindi', 'Turkish', 'German', 'Italian', 'Russian',
];

/** Builds the request for translating a chat message. */
function translatePrompt(input) {
  const text = clean(input?.text, 2000);
  if (!text) throw new Error('Nothing to translate.');
  const wanted = clean(input?.target, 40);
  const target = LANGUAGES.find((l) => l.toLowerCase() === wanted.toLowerCase()) || 'English';
  return {
    prompt:
      `Translate this business chat message into ${target}. Keep numbers, units, ` +
      'product names, Incoterms (FOB, CIF…) and bracketed placeholders unchanged. ' +
      'Keep the tone. If it is already in ' + target + ', return it unchanged. ' +
      'source_language is the English name of the original language.\n' +
      `Message: """${text}"""`,
    schema: {
      type: 'OBJECT',
      properties: { translation: { type: 'STRING' }, source_language: { type: 'STRING' } },
      required: ['translation', 'source_language'],
    },
  };
}

/** Strips anything that looks like contact details or links from AI text. */
function scrubContacts(text) {
  return String(text)
    .replace(/https?:\/\/\S+/gi, '')
    .replace(/[\w.+-]+@[\w-]+\.[\w.]+/g, '')
    .replace(/\+?\d[\d\s().-]{7,}\d/g, '')
    .replace(/[ \t]{2,}/g, ' ')
    .trim();
}

/** Validates and trims model output for a task. */
function sanitizeOutput(task, raw, categoryIds = new Set()) {
  const data = typeof raw === 'string' ? JSON.parse(raw) : raw;
  if (task === 'product_description') {
    const description = scrubContacts(clean(data?.description, 2000));
    if (description.length < 20) throw new Error('The AI returned an empty draft.');
    return { description };
  }
  if (task === 'buying_request') {
    const categoryId = clean(data?.category_id, 60);
    return {
      product_name: scrubContacts(clean(data?.product_name, 120)),
      quantity: clean(data?.quantity, 80),
      destination_country: clean(data?.destination_country, 80),
      details: scrubContacts(clean(data?.details, 2000)),
      category_id: categoryIds.has(categoryId) ? categoryId : '',
    };
  }
  if (task === 'translate') {
    // A translation must stay faithful, so contact details are not scrubbed.
    const translation = clean(data?.translation, 4000);
    if (!translation) throw new Error('The AI returned an empty draft.');
    return { translation, source_language: clean(data?.source_language, 40) || 'Unknown' };
  }
  if (task === 'chat_reply') {
    const replies = (Array.isArray(data?.replies) ? data.replies : [])
      .map((r) => scrubContacts(clean(r, 400)))
      .filter((r) => r.length >= 2);
    if (!replies.length) throw new Error('The AI returned an empty draft.');
    return { replies: [...new Set(replies)].slice(0, 3) };
  }
  throw new Error('Unknown task.');
}

module.exports = {
  DEFAULT_MODEL,
  DAILY_LIMITS,
  SYSTEM,
  dailyLimit,
  dayKey,
  productDescriptionPrompt,
  buyingRequestPrompt,
  chatReplyPrompt,
  translatePrompt,
  LANGUAGES,
  scrubContacts,
  sanitizeOutput,
  chooseModel,
  markUnavailable,
};
