'use strict';

const http = require('node:http');

const { HttpError } = require('./http-error');
const { createApi } = require('./routes');
const { isDbUnavailable } = require('./db/errors');
const { createLimiter } = require('./ratelimit');
const { createMetrics, routeKey } = require('./metrics');

const ANTHROPIC_URL = 'https://api.anthropic.com/v1/messages';
const ANTHROPIC_VERSION = '2023-06-01';
const MOCK_PREFIX =
  '[ТЕСТОВЫЙ РЕЖИМ: ключ Claude API не задан, это не настоящий ответ ИИ] ';

/** Hard limits for one request (protect the budget and the upstream API). */
const LIMITS = {
  bodyBytes: 7 * 1024 * 1024,
  messages: 20,
  textChars: 9000, // one message (the system prompt carries the catalog and the shops)
  totalChars: 24000, // system + all messages
  images: 2,
  imageBase64Chars: 6 * 1024 * 1024,
};

function intEnv(env, name, fallback) {
  const n = Number.parseInt(env[name] ?? '', 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

const GEMINI_URL = 'https://generativelanguage.googleapis.com/v1beta/models';

/**
 * Which AI answers: AI_PROVIDER=gemini|claude forces it; otherwise Claude when
 * ANTHROPIC_API_KEY is set, else Gemini when GEMINI_API_KEY is set.
 */
function pickProvider(env) {
  const forced = (env.AI_PROVIDER || '').trim().toLowerCase();
  if (forced === 'gemini' || forced === 'claude') return forced;
  if ((env.ANTHROPIC_API_KEY || '').trim()) return 'claude';
  if ((env.GEMINI_API_KEY || '').trim()) return 'gemini';
  return 'claude';
}

/** Like intEnv, but 0 is a valid value. */
function msEnv(env, name, fallback) {
  const raw = env[name];
  if (raw === undefined || raw === '') return fallback;
  const n = Number(raw);
  return Number.isFinite(n) && n >= 0 ? n : fallback;
}

/**
 * Photos of people go to the AI provider only when the operator allows it.
 *
 * Google's Gemini API terms treat the free quota as "Unpaid Services": the content
 * sent is used to improve Google products, may be read by human reviewers, and
 * personal information must not be sent. So for Gemini the default is OFF unless
 * the operator declares a paid (billed) project with GEMINI_BILLING=paid. An explicit
 * PHOTO_ANALYSIS=on|off always wins (and `on` without `paid` is the operator's own
 * risk, the server prints a warning at start). Other providers: default OFF too,
 * their terms were not checked.
 */
function readPhotoPolicy(env, provider) {
  const billingRaw = (env.GEMINI_BILLING || '').trim().toLowerCase();
  const billing = billingRaw === 'paid' || billingRaw === 'free' ? billingRaw : 'unknown';
  const explicit = (env.PHOTO_ANALYSIS || '').trim().toLowerCase();
  const photoAnalysis =
    explicit === 'on' ? true : explicit === 'off' ? false : provider === 'gemini' && billing === 'paid';
  return { photoAnalysis, dataUse: provider === 'gemini' ? billing : 'unknown' };
}

function readConfig(env) {
  const provider = pickProvider(env);
  const claudeModel = (env.CLAUDE_MODEL || 'claude-haiku-5-5').trim();
  const geminiModel = (env.GEMINI_MODEL || 'gemini-3.1-flash-lite').trim();
  return {
    provider,
    apiKey: (
      (provider === 'gemini' ? env.GEMINI_API_KEY : env.ANTHROPIC_API_KEY) || ''
    ).trim(),
    model: provider === 'gemini' ? geminiModel : claudeModel,
    // tried when the main Gemini model keeps answering "high demand" (503)
    fallbackModel: (env.GEMINI_FALLBACK_MODEL ?? 'gemini-flash-lite-latest').trim(),
    appToken: (env.APP_TOKEN || '').trim(),
    maxOutputTokens: intEnv(env, 'MAX_OUTPUT_TOKENS', 600),
    ratePerMinute: intEnv(env, 'RATE_LIMIT_PER_MIN', 20),
    dailyTokenBudget: intEnv(env, 'DAILY_TOKEN_BUDGET', 200000),
    upstreamTimeoutMs: intEnv(env, 'UPSTREAM_TIMEOUT_MS', 45000),
    // the whole answer, retries and the fallback model included, must fit before
    // the app gives up (it waits 60 s)
    aiDeadlineMs: intEnv(env, 'AI_DEADLINE_MS', 55000),
    retryDelayMs: msEnv(env, 'UPSTREAM_RETRY_MS', 800),
    forceMock: env.MOCK === '1',
    ...readPhotoPolicy(env, provider),
  };
}

function sniffImageType(b64) {
  // JPEG starts with /9j/, PNG with iVBOR, WebP (RIFF) with UklGR
  if (b64.startsWith('/9j/')) return 'image/jpeg';
  if (b64.startsWith('iVBOR')) return 'image/png';
  if (b64.startsWith('UklGR')) return 'image/webp';
  return null;
}

/** Validates the app request and returns a clean copy. */
function validateChatBody(body, config) {
  if (!body || typeof body !== 'object') {
    throw new HttpError(400, 'bad_request', 'Body must be a JSON object');
  }
  const { system, messages, json, temperature, maxTokens } = body;
  if (!Array.isArray(messages) || messages.length === 0) {
    throw new HttpError(400, 'bad_request', '"messages" must be a non-empty list');
  }
  if (messages.length > LIMITS.messages) {
    throw new HttpError(413, 'too_long', 'Too many messages');
  }
  let total = 0;
  if (system !== undefined) {
    if (typeof system !== 'string') {
      throw new HttpError(400, 'bad_request', '"system" must be a string');
    }
    total += system.length;
  }
  let imageCount = 0;
  const clean = [];
  for (const m of messages) {
    if (!m || (m.role !== 'user' && m.role !== 'assistant')) {
      throw new HttpError(400, 'bad_request', 'Message role must be user or assistant');
    }
    if (typeof m.content !== 'string' || m.content.trim() === '') {
      throw new HttpError(400, 'bad_request', 'Message content must be a non-empty string');
    }
    if (m.content.length > LIMITS.textChars) {
      throw new HttpError(413, 'too_long', 'A message is too long');
    }
    total += m.content.length;
    const images = [];
    if (m.images !== undefined) {
      if (!Array.isArray(m.images) || m.role !== 'user') {
        throw new HttpError(400, 'bad_request', 'Only user messages can carry images');
      }
      for (const img of m.images) {
        imageCount += 1;
        if (typeof img !== 'string' || img.length === 0 || imageCount > LIMITS.images) {
          throw new HttpError(413, 'too_long', 'Too many or invalid images');
        }
        if (img.length > LIMITS.imageBase64Chars) {
          throw new HttpError(413, 'too_long', 'An image is too large');
        }
        const type = sniffImageType(img);
        if (!type) {
          throw new HttpError(415, 'bad_image', 'Only JPEG, PNG or WebP images are accepted');
        }
        images.push({ type, data: img });
      }
    }
    clean.push({ role: m.role, content: m.content, images });
  }
  if (total > LIMITS.totalChars) {
    throw new HttpError(413, 'too_long', 'The request is too long');
  }
  if (clean[clean.length - 1].role !== 'user') {
    throw new HttpError(400, 'bad_request', 'The last message must be from the user');
  }
  const wantsJson = json === true;
  let temp = typeof temperature === 'number' ? temperature : undefined;
  if (temp !== undefined) temp = Math.min(1, Math.max(0, temp));
  const requested = Number.isInteger(maxTokens) && maxTokens > 0 ? maxTokens : config.maxOutputTokens;
  return {
    system: typeof system === 'string' && system.trim() ? system : undefined,
    messages: clean,
    json: wantsJson,
    temperature: temp,
    maxTokens: Math.min(requested, config.maxOutputTokens),
  };
}

function toAnthropicBody(req, config) {
  let system = req.system || '';
  if (req.json) {
    system +=
      '\n\nReply with ONE valid JSON object only: no markdown fences, no text before or after it.';
  }
  const messages = req.messages.map((m) => {
    if (m.images.length === 0) return { role: m.role, content: m.content };
    return {
      role: m.role,
      content: [
        ...m.images.map((i) => ({
          type: 'image',
          source: { type: 'base64', media_type: i.type, data: i.data },
        })),
        { type: 'text', text: m.content },
      ],
    };
  });
  const body = { model: config.model, max_tokens: req.maxTokens, messages };
  if (system.trim()) body.system = system.trim();
  if (req.temperature !== undefined) body.temperature = req.temperature;
  return body;
}

/** The same validated request, in the shape of Gemini's generateContent. */
function toGeminiBody(req, config) {
  let system = req.system || '';
  if (req.json) {
    system +=
      '\n\nReply with ONE valid JSON object only: no markdown fences, no text before or after it.';
  }
  const contents = req.messages.map((m) => ({
    role: m.role === 'assistant' ? 'model' : 'user',
    parts: [
      ...m.images.map((i) => ({ inlineData: { mimeType: i.type, data: i.data } })),
      { text: m.content },
    ],
  }));
  const generationConfig = { maxOutputTokens: req.maxTokens };
  if (req.temperature !== undefined) generationConfig.temperature = req.temperature;
  if (req.json) generationConfig.responseMimeType = 'application/json';
  // 2.5 Flash "thinks" first and the thoughts eat the output budget: the
  // consultant needs short direct answers, so thinking is switched off
  if (/2\.5-flash/.test(config.model)) {
    generationConfig.thinkingConfig = { thinkingBudget: 0 };
  }
  const body = { contents, generationConfig };
  if (system.trim()) body.systemInstruction = { parts: [{ text: system.trim() }] };
  return body;
}

function createApp({
  env = process.env,
  fetchImpl = fetch,
  now = () => Date.now(),
  // a pg Pool; without it only /health and /v1/chat work
  db = null,
} = {}) {
  const config = readConfig(env);
  const api = createApi({ db, env, now });
  const mock = config.forceMock || config.apiKey === '';

  const chatLimiter = createLimiter({ limit: config.ratePerMinute, windowMs: 60000, now });
  const metrics = createMetrics({ now });
  const budget = { day: '', used: 0 };

  function today() {
    return new Date(now()).toISOString().slice(0, 10);
  }

  function rollBudget() {
    const d = today();
    if (budget.day !== d) {
      budget.day = d;
      budget.used = 0;
    }
  }


  function checkBudget() {
    rollBudget();
    if (budget.used >= config.dailyTokenBudget) {
      throw new HttpError(429, 'budget_exceeded', 'The daily AI budget is used up', {
        retryAfter: 3600,
      });
    }
  }

  function authorize(req) {
    if (!config.appToken) return;
    if (req.headers['x-app-token'] !== config.appToken) {
      throw new HttpError(401, 'unauthorized', 'Missing or wrong app token');
    }
  }

  async function readBody(req, maxBytes = LIMITS.bodyBytes) {
    const chunks = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > maxBytes) {
        throw new HttpError(413, 'too_long', 'The request body is too large');
      }
      chunks.push(chunk);
    }
    try {
      return JSON.parse(Buffer.concat(chunks).toString('utf8'));
    } catch {
      throw new HttpError(400, 'bad_request', 'Invalid JSON');
    }
  }

  /** Milliseconds left before the deadline, or a 504 when none are left. */
  function left(deadline, who) {
    const ms = deadline - Date.now();
    if (ms <= 0) throw new HttpError(504, 'upstream_timeout', `${who} did not answer in time`);
    return ms;
  }

  async function callClaude(clean, deadline) {
    let res;
    try {
      res = await fetchImpl(ANTHROPIC_URL, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-api-key': config.apiKey,
          'anthropic-version': ANTHROPIC_VERSION,
        },
        body: JSON.stringify(toAnthropicBody(clean, config)),
        signal: AbortSignal.timeout(Math.min(config.upstreamTimeoutMs, left(deadline, 'Claude'))),
      });
    } catch (e) {
      if (e instanceof HttpError) throw e;
      if (e && (e.name === 'TimeoutError' || e.name === 'AbortError')) {
        throw new HttpError(504, 'upstream_timeout', 'Claude did not answer in time');
      }
      throw new HttpError(503, 'upstream_unavailable', 'Claude API is not reachable');
    }
    if (res.status === 429) {
      throw new HttpError(429, 'upstream_rate_limited', 'Claude API is busy, try again later', {
        retryAfter: Number(res.headers.get('retry-after')) || 30,
      });
    }
    if (res.status === 401 || res.status === 403) {
      // never leak details about the key
      throw new HttpError(502, 'upstream_auth', 'The server is not configured correctly');
    }
    if (!res.ok) {
      throw new HttpError(503, 'upstream_unavailable', 'Claude API is unavailable');
    }
    let data;
    try {
      data = await res.json();
    } catch {
      throw new HttpError(502, 'upstream_bad_response', 'Unreadable answer from Claude');
    }
    const text = Array.isArray(data.content)
      ? data.content
          .filter((b) => b && b.type === 'text')
          .map((b) => b.text)
          .join('')
      : '';
    if (!text.trim()) {
      throw new HttpError(502, 'upstream_bad_response', 'Empty answer from Claude');
    }
    const usage = {
      inputTokens: data.usage?.input_tokens ?? 0,
      outputTokens: data.usage?.output_tokens ?? 0,
    };
    return { text, usage };
  }

  async function callGemini(clean, deadline) {
    let res;
    const models = [config.model, config.fallbackModel].filter(
      (m, i, all) => m && all.indexOf(m) === i,
    );
    // Gemini answers "high demand" (503) in spikes: the main model gets a
    // couple of quick retries, then the next model in the list takes over
    for (const [i, model] of models.entries()) {
      const last = i === models.length - 1;
      for (let attempt = 0; ; attempt += 1) {
        try {
          res = await fetchImpl(`${GEMINI_URL}/${encodeURIComponent(model)}:generateContent`, {
            method: 'POST',
            // the key goes in a header, never in the URL (URLs end up in logs)
            headers: { 'content-type': 'application/json', 'x-goog-api-key': config.apiKey },
            body: JSON.stringify(toGeminiBody(clean, config)),
            // a slow main model must leave time for the fallback (the app waits 60 s)
            signal: AbortSignal.timeout(
              Math.min(last ? config.upstreamTimeoutMs : Math.min(config.upstreamTimeoutMs, 15000), left(deadline, 'Gemini')),
            ),
          });
        } catch (e) {
          if (e instanceof HttpError) throw e;
          if (!last) {
            res = null;
            break;
          }
          if (e && (e.name === 'TimeoutError' || e.name === 'AbortError')) {
            throw new HttpError(504, 'upstream_timeout', 'Gemini did not answer in time');
          }
          throw new HttpError(503, 'upstream_unavailable', 'Gemini API is not reachable');
        }
        if (res.status === 503 || res.status === 500) {
          const delay = config.retryDelayMs * (attempt + 1);
          // retry only when the delay still leaves time for an answer
          if (attempt < (last ? 2 : 1) && deadline - Date.now() > delay + 1000) {
            await new Promise((r) => setTimeout(r, delay));
            continue;
          }
        }
        break;
      }
      if (res && res.status !== 503 && res.status !== 500) break;
    }
    if (res.status === 429) {
      throw new HttpError(429, 'upstream_rate_limited', 'Gemini API is busy, try again later', {
        retryAfter: Number(res.headers.get('retry-after')) || 30,
      });
    }
    if (res.status === 401 || res.status === 403) {
      throw new HttpError(502, 'upstream_auth', 'The server is not configured correctly');
    }
    if (!res.ok) {
      // Gemini answers 400 for a wrong key too: tell it apart from a bad request
      let msg = '';
      try {
        msg = String((await res.json())?.error?.message || '');
      } catch {
        // no details: treated as unavailable below
      }
      if (res.status === 400 && /api key/i.test(msg)) {
        throw new HttpError(502, 'upstream_auth', 'The server is not configured correctly');
      }
      throw new HttpError(503, 'upstream_unavailable', 'Gemini API is unavailable');
    }
    let data;
    try {
      data = await res.json();
    } catch {
      throw new HttpError(502, 'upstream_bad_response', 'Unreadable answer from Gemini');
    }
    const parts = data?.candidates?.[0]?.content?.parts;
    const text = Array.isArray(parts)
      ? parts
          .filter((p) => p && typeof p.text === 'string' && !p.thought)
          .map((p) => p.text)
          .join('')
      : '';
    if (!text.trim()) {
      // blocked by a safety filter, or cut before any text
      throw new HttpError(502, 'upstream_bad_response', 'Empty answer from Gemini');
    }
    const u = data.usageMetadata || {};
    const usage = {
      inputTokens: u.promptTokenCount ?? 0,
      outputTokens: (u.candidatesTokenCount ?? 0) + (u.thoughtsTokenCount ?? 0),
    };
    return { text, usage };
  }

  function mockAnswer(clean) {
    if (clean.json) {
      throw new HttpError(
        503,
        'mock_no_structured',
        'Structured answers are not available in test mode',
      );
    }
    const last = clean.messages[clean.messages.length - 1].content;
    return {
      text:
        MOCK_PREFIX +
        'Я не могу дать настоящий совет без ключа ИИ (Gemini или Claude). ' +
        `Ваш вопрос: «${last.slice(0, 120)}».`,
      usage: { inputTokens: 0, outputTokens: 0 },
    };
  }

  const server = http.createServer(async (req, res) => {
    const send = (status, payload, headers = {}) => {
      const body = JSON.stringify(payload);
      res.writeHead(status, {
        'content-type': 'application/json; charset=utf-8',
        'content-length': Buffer.byteLength(body),
        'cache-control': 'no-store',
        ...headers,
      });
      res.end(body);
    };
    const sendReply = (reply, extra = {}) => {
      if (reply.body === null) {
        res.writeHead(reply.status, { 'cache-control': 'no-store', ...extra, ...reply.headers });
        return res.end();
      }
      if (reply.raw) {
        res.writeHead(reply.status, {
          'content-length': Buffer.byteLength(reply.body),
          'cache-control': 'no-store',
          ...extra,
          ...reply.headers,
        });
        return res.end(reply.body);
      }
      return send(reply.status, reply.body, { ...extra, ...reply.headers });
    };
    const started = process.hrtime.bigint();
    res.on('finish', () => {
      const path = (req.url || '').split('?')[0];
      const known = path === '/health' || path === '/v1/chat' || api.isApiPath(path);
      metrics.record(routeKey(req.method, path, known), Number(process.hrtime.bigint() - started) / 1e6);
    });
    try {
      const url = new URL(req.url, 'http://localhost');
      if (req.method === 'GET' && url.pathname === '/v1/metrics') {
        authorize(req);
        rollBudget();
        return send(200, {
          ...metrics.snapshot(),
          budget: { day: budget.day, usedTokens: budget.used, limitTokens: config.dailyTokenBudget },
        });
      }
      if (req.method === 'GET' && url.pathname === '/health') {
        return send(200, {
          ok: true,
          mode: mock ? 'mock' : config.provider,
          model: mock ? null : config.model,
          // the app shows the photo step only when this is true
          photoAnalysis: mock ? false : config.photoAnalysis,
          // how the AI provider may use what is sent: paid | free | unknown | none (mock)
          dataUse: mock ? 'none' : config.dataUse,
        });
      }
      if (req.method === 'POST' && url.pathname === '/v1/chat') {
        authorize(req);
        chatLimiter.hit(req.socket.remoteAddress || 'unknown');
        checkBudget();
        const clean = validateChatBody(await readBody(req), config);
        if (!mock && !config.photoAnalysis && clean.messages.some((m) => m.images.length > 0)) {
          // refused here, before anything reaches the AI provider
          throw new HttpError(
            503,
            'photo_analysis_disabled',
            'Photo analysis is switched off on this server',
          );
        }
        let result;
        if (mock) {
          result = mockAnswer(clean);
        } else {
          const t0 = Date.now();
          const deadline = t0 + config.aiDeadlineMs;
          result =
            config.provider === 'gemini' ? await callGemini(clean, deadline) : await callClaude(clean, deadline);
          metrics.record('AI model call', Date.now() - t0);
        }
        rollBudget();
        budget.used += result.usage.inputTokens + result.usage.outputTokens;
        return send(200, { text: result.text, mock, usage: result.usage });
      }
      if (api.isApiPath(url.pathname)) {
        // the app API needs the shared app token when one is configured; the
        // admin panel has its own sign-in instead
        if (url.pathname.startsWith('/v1/')) authorize(req);
        // a 64 KB cap is plenty for catalog, profile and event requests
        const reply = await api.handle(req, url, () => readBody(req, 64 * 1024));
        const extra = api.isAdminPath(url.pathname) ? api.adminHeaders : {};
        return sendReply(reply, extra);
      }
      throw new HttpError(404, 'not_found', 'Not found');
    } catch (e) {
      if (e instanceof HttpError) {
        const headers = e.extra.retryAfter ? { 'retry-after': String(e.extra.retryAfter) } : {};
        return send(e.status, { error: e.code, message: e.message, ...e.extra }, headers);
      }
      if (isDbUnavailable(e)) {
        // the database is down or too slow: the AI proxy and /health keep working
        console.error('database unavailable:', (e && e.code) || (e && e.name));
        return send(
          503,
          { error: 'db_unavailable', message: 'The database is not available, try again later' },
          { 'retry-after': '5' },
        );
      }
      // unexpected: no details to the client, nothing sensitive in the log
      console.error('unexpected error:', e && e.name, e && e.code);
      return send(500, { error: 'internal', message: 'Internal error' });
    }
  });

  return { server, config, mock, budget, api, metrics };
}

module.exports = {
  createApp,
  validateChatBody,
  toAnthropicBody,
  toGeminiBody,
  readConfig,
  MOCK_PREFIX,
  LIMITS,
};
