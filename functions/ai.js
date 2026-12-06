'use strict';

// AI assistant (Gemini on Vertex AI, billed to the project's Blaze plan).
//   aiAssist({task: 'product_description' | 'buying_request' | 'chat_reply' | 'translate', input})
// Requires a signed-in, non-suspended member; limited per day by plan
// (ai_usage/{uid}). Outputs are validated before returning.

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { logger } = require('firebase-functions');
const { getFirestore } = require('firebase-admin/firestore');
const P = require('./ai_prompts');

let client;
function genai() {
  if (!client) {
    const { GoogleGenAI } = require('@google/genai');
    client = new GoogleGenAI({
      vertexai: true,
      project: process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT,
      // The global endpoint serves the newest Gemini models.
      location: process.env.AI_LOCATION || 'global',
    });
  }
  return client;
}

// Model in use, resolved once per instance. Models get retired over time, so
// if the configured one is missing we pick the newest available Flash model.
let resolvedModel = process.env.AI_MODEL || null;

async function pickModel() {
  if (resolvedModel) return resolvedModel;
  try {
    const names = [];
    const pager = await genai().models.list({ config: { queryBase: true, pageSize: 200 } });
    for await (const m of pager) names.push(String(m.name || '').split('/').pop());
    resolvedModel = P.chooseModel(names) || P.DEFAULT_MODEL;
  } catch (e) {
    logger.warn('Model list unavailable', { error: String(e?.message || e) });
    resolvedModel = P.DEFAULT_MODEL;
  }
  logger.info('AI model selected', { model: resolvedModel });
  return resolvedModel;
}

async function generate(built) {
  const request = (model) =>
    genai().models.generateContent({
      model,
      contents: built.prompt,
      config: {
        systemInstruction: P.SYSTEM,
        temperature: 0.4,
        // Newer models spend part of this on internal reasoning, so leave
        // plenty of room for the JSON answer itself.
        maxOutputTokens: 8192,
        responseMimeType: 'application/json',
        responseSchema: built.schema,
      },
    });
  const model = await pickModel();
  // Vertex can briefly refuse with 429/503 under load (new projects start
  // with small shared quotas): back off and retry a couple of times.
  const attempt = async (name) => {
    for (let i = 0; ; i++) {
      try {
        return await request(name);
      } catch (e) {
        if (![429, 500, 503].includes(e?.status) || i >= 2) throw e;
        await new Promise((r) => setTimeout(r, 1500 * 2 ** i));
      }
    }
  };
  try {
    return await attempt(model);
  } catch (e) {
    // Retired/unknown model: rediscover once and retry.
    if (e?.status === 404 && !process.env.AI_MODEL) {
      resolvedModel = null;
      P.markUnavailable(model);
      const next = await pickModel();
      if (next !== model) return await attempt(next);
    }
    throw e;
  }
}

exports.aiAssist = onCall({ region: 'us-central1', timeoutSeconds: 90 }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to use AI drafting.');
  const { task, input } = request.data || {};

  let built;
  try {
    if (task === 'product_description') built = P.productDescriptionPrompt(input);
    else if (task === 'buying_request') built = P.buyingRequestPrompt(input);
    else if (task === 'chat_reply') built = P.chatReplyPrompt(input);
    else if (task === 'translate') built = P.translatePrompt(input);
    else throw new HttpsError('invalid-argument', 'Unknown AI task.');
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    throw new HttpsError('invalid-argument', e.message);
  }

  const db = getFirestore();
  const user = (await db.doc(`users/${uid}`).get()).data();
  if (!user) throw new HttpsError('failed-precondition', 'Complete your profile first.');
  if (user.status === 'suspended') throw new HttpsError('permission-denied', 'Your account is suspended.');

  // Reserve one use for today (transaction so parallel calls can't exceed it).
  const limit = P.dailyLimit(user.plan_id || 'free');
  const today = P.dayKey();
  const usageRef = db.doc(`ai_usage/${uid}`);
  const used = await db.runTransaction(async (tx) => {
    const usage = (await tx.get(usageRef)).data();
    const count = usage?.day === today ? usage.count || 0 : 0;
    if (count >= limit) {
      throw new HttpsError(
        'resource-exhausted',
        `You've used all ${limit} AI drafts for today. Upgrade your plan for more.`,
      );
    }
    tx.set(usageRef, { day: today, count: count + 1, updated_at: new Date() });
    return count + 1;
  });

  try {
    let result;
    try {
      result = P.sanitizeOutput(task, (await generate(built)).text, built.categoryIds);
    } catch (parseError) {
      // An occasional cut-off or malformed reply: try once more.
      if (!(parseError instanceof SyntaxError)) throw parseError;
      result = P.sanitizeOutput(task, (await generate(built)).text, built.categoryIds);
    }
    logger.info('AI draft', { uid, task, used, limit });
    return { result, remaining: Math.max(0, limit - used) };
  } catch (e) {
    // Give the use back if generation failed.
    await usageRef.set({ day: today, count: Math.max(0, used - 1), updated_at: new Date() });
    // ("message" is reserved by the logger, so the reason goes in "error".)
    logger.error('AI generation failed', {
      task,
      status: e?.status,
      model: resolvedModel,
      error: String(e?.message || e).slice(0, 800),
    });
    const disabled = /SERVICE_DISABLED|has not been used|is disabled/i.test(String(e?.message));
    throw new HttpsError(
      'unavailable',
      disabled
        ? 'AI drafting isn\'t switched on for this project yet.'
        : 'The AI assistant is busy right now. Please try again.',
    );
  }
});
