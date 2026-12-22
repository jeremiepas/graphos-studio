// mnemo-space-chat: the SSE reader of the Mnemo page (public/mnemo/chat-stream.js).
// It posts with the session cookie and the CSRF header, cuts the stream into
// frames and reports refusals and failures. No network, no browser.

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const chat = require('../../public/mnemo/chat-stream.js');
const fixture = fs.readFileSync(
  path.join(__dirname, '../Mnemo/fixtures/console-chat/chat-stream.txt'), 'utf8');

const frames = (chunks) => {
  const out = [];
  const parser = chat.createParser((f) => out.push(f));
  chunks.forEach((c) => parser.push(c));
  return out;
};

/** A fake Response whose body yields `chunks` (strings) as bytes. */
function streamed(chunks, status = 200) {
  const enc = new TextEncoder();
  let i = 0;
  return {
    ok: status >= 200 && status < 300,
    status,
    text: () => Promise.resolve(chunks.join('')),
    body: { getReader: () => ({
      read: () => Promise.resolve(i < chunks.length
        ? { done: false, value: enc.encode(chunks[i++]) }
        : { done: true, value: undefined })
    }) }
  };
}

function run(response, request = { turn: 3, url: '/api/chat', csrf: 'tok', body: '{"model":"m"}' }) {
  const seen = { init: null, url: null, messages: [] };
  const env = {
    fetch: (url, init) => { seen.url = url; seen.init = init; return typeof response === 'function' ? response() : Promise.resolve(response); },
    TextDecoder,
    AbortController
  };
  return new Promise((resolve) => {
    const handle = chat.start(env, request, (m) => {
      seen.messages.push(m);
      if (m.kind !== 'frame') resolve(seen);
    });
    seen.handle = handle;
  });
}

test('the fixture of the console is cut into its seven frames, in order', () => {
  const got = frames([fixture]);
  assert.deepEqual(got.map((f) => f.event),
    ['start', 'tool_call', 'tool_result', 'delta', 'citation', 'usage', 'done']);
  assert.deepEqual(JSON.parse(got[0].data), { model: 'claude-sonnet', tools: true });
  assert.equal(JSON.parse(got[3].data).text, 'The run run|poc|r1 is the one to look at.');
});

test('a frame split over any chunk boundary is read the same', () => {
  const whole = frames([fixture]);
  for (let cut = 1; cut < fixture.length; cut += 7) {
    assert.deepEqual(frames([fixture.slice(0, cut), fixture.slice(cut)]), whole);
  }
});

test('CRLF line ends, comments and multi-line data are read', () => {
  const got = frames([': keep-alive\r\n\r\nevent: delta\r\ndata: a\r\ndata: b\r\n\r\n']);
  assert.deepEqual(got, [{ event: 'delta', data: 'a\nb' }]);
  assert.deepEqual(frames(['event: x\r', '\ndata: 1\r', '\n\r', '\n']), [{ event: 'x', data: '1' }]);
});

test('an unfinished frame at the end is not a frame', () => {
  assert.deepEqual(frames(['event: delta\ndata: {"text":"cut']), []);
});

test('the request is a same-origin POST with the CSRF header and the body as given', async () => {
  const seen = await run(streamed([fixture]));
  assert.equal(seen.url, '/api/chat');
  assert.equal(seen.init.method, 'POST');
  assert.equal(seen.init.credentials, 'same-origin');
  assert.equal(seen.init.headers['X-CSRF-Token'], 'tok');
  assert.equal(seen.init.headers['Content-Type'], 'application/json');
  assert.equal(seen.init.body, '{"model":"m"}');
});

test('every frame reaches Elm tagged with its turn, then the end', async () => {
  const seen = await run(streamed([fixture.slice(0, 100), fixture.slice(100)]));
  assert.ok(seen.messages.every((m) => m.turn === 3));
  assert.deepEqual(seen.messages.map((m) => m.kind),
    ['frame', 'frame', 'frame', 'frame', 'frame', 'frame', 'frame', 'end']);
  assert.equal(seen.messages[0].event, 'start');
  assert.equal(typeof seen.messages[0].data, 'string');
});

test('a refusal before the stream is reported with its status and message', async () => {
  const seen = await run(streamed(['{"error":"unknown model x"}'], 400));
  assert.deepEqual(seen.messages, [{ turn: 3, kind: 'refused', status: 400, message: 'unknown model x' }]);
  const plain = await run(streamed(['not found\n'], 404));
  assert.deepEqual(plain.messages, [{ turn: 3, kind: 'refused', status: 404, message: 'not found' }]);
});

test('a network failure is reported once, as failed', async () => {
  const seen = await run(() => Promise.reject(new TypeError('Failed to fetch')));
  assert.deepEqual(seen.messages, [{ turn: 3, kind: 'failed', message: 'Failed to fetch' }]);
});

test('a stream that breaks half way keeps its frames and ends as failed', async () => {
  const enc = new TextEncoder();
  let n = 0;
  const response = { ok: true, status: 200, body: { getReader: () => ({
    read: () => (n++ === 0
      ? Promise.resolve({ done: false, value: enc.encode(fixture.slice(0, 60)) })
      : Promise.reject(new Error('network error')))
  }) } };
  const seen = await run(response);
  assert.deepEqual(seen.messages.map((m) => m.kind), ['frame', 'failed']);
});

test('after abort nothing more is reported', async () => {
  let release;
  const response = { ok: true, status: 200, body: { getReader: () => ({
    read: () => new Promise((resolve) => { release = resolve; })
  }) } };
  const messages = [];
  const handle = chat.start({ fetch: () => Promise.resolve(response), TextDecoder, AbortController },
    { turn: 1, url: '/api/chat', csrf: 't', body: '{}' }, (m) => messages.push(m));
  await new Promise((r) => setImmediate(r));
  handle.abort();
  release({ done: false, value: new TextEncoder().encode('event: delta\ndata: {}\n\n') });
  await new Promise((r) => setImmediate(r));
  assert.deepEqual(messages, []);
});

test('the source has no eval and no innerHTML', () => {
  const src = fs.readFileSync(path.join(__dirname, '../../public/mnemo/chat-stream.js'), 'utf8');
  assert.doesNotMatch(src, /eval\(|new Function|innerHTML|outerHTML|document\.write/);
});
