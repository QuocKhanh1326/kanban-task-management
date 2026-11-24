import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import test from 'node:test';

// Thực thi handler thật với dịch vụ giả; không đọc khóa hoặc gửi request ra mạng.
function setup({ secret = 'bi-mat-chi-dung-kiem-thu', fcmError, devices = [], databaseError } = {}) {
  const calls = { client: 0, fetch: 0, deleted: [], payloads: [] };
  let handler;
  const account = { private_key: 'AA==', client_email: 'kiem-thu@example.invalid', project_id: 'kiem-thu' };
  const env = {
    PUSH_WEBHOOK_SECRET: secret,
    FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify(account),
    SUPABASE_URL: 'https://kiem-thu.invalid',
    SUPABASE_SERVICE_ROLE_KEY: 'chi-dung-kiem-thu',
  };
  const source = readFileSync(new URL('./index.ts', import.meta.url), 'utf8')
    .replace(/^import .*;\r?\n/gm, '');
  runInNewContext(stripTypeScriptTypes(source), {
    Deno: { env: { get: (name) => env[name] }, serve: (value) => { handler = value; } },
    createClient: () => {
      calls.client++;
      return { from: () => ({
        select: () => ({ eq: async () => ({ data: devices, error: databaseError }) }),
        delete: () => ({ in: async (_, tokens) => { calls.deleted.push(...tokens); } }),
      }) };
    },
    serviceAccount: account,
    crypto: { subtle: { importKey: async () => ({}), sign: async () => new Uint8Array([1]).buffer } },
    TextEncoder, Uint8Array, Response, Request, atob, btoa, console: { error() {} },
    fetch: async (url, options) => {
      calls.fetch++;
      if (url === 'https://oauth2.googleapis.com/token') {
        return Response.json({ access_token: 'chi-dung-kiem-thu' });
      }
      calls.payloads.push(JSON.parse(options.body));
      return fcmError ? Response.json(fcmError, { status: 400 }) : Response.json({});
    },
  });
  return {
    calls,
    request: ({ method = 'POST', header, body = { user_id: 'nguoi-nhan-thu' } } = {}) =>
      handler(new Request('https://kiem-thu.invalid', {
        method,
        headers: header ? { 'x-kanban-webhook-secret': header } : {},
        ...(method === 'POST' ? { body: JSON.stringify(body) } : {}),
      })),
  };
}

test('Thiếu bí mật máy chủ trả 503 và không truy cập dịch vụ', async () => {
  // Dùng chuỗi rỗng để mô phỏng bí mật chưa cấu hình.
  const missing = setup({ secret: '' });
  assert.equal((await missing.request()).status, 503);
  assert.equal(missing.calls.client + missing.calls.fetch, 0);
});

for (const header of [undefined, 'bi-mat-sai']) {
  test('Thiếu hoặc sai xác thực bị chặn trước khi tra token: ' + String(header), async () => {
    const h = setup();
    assert.equal((await h.request({ header })).status, 401);
    assert.equal(h.calls.client + h.calls.fetch, 0);
  });
}

test('Nguồn hợp lệ vẫn xử lý danh sách thiết bị rỗng', async () => {
  const h = setup();
  assert.equal((await h.request({ header: 'bi-mat-chi-dung-kiem-thu' })).status, 200);
  assert.equal(h.calls.client, 1);
  assert.equal(h.calls.fetch, 0);
});

test('Phương thức ngoài POST trả 405', async () => {
  const h = setup();
  assert.equal((await h.request({ method: 'GET' })).status, 405);
  assert.equal(h.calls.client + h.calls.fetch, 0);
});

test('Thiếu người nhận trả 400, không tra token', async () => {
  const h = setup();
  assert.equal((await h.request({ header: 'bi-mat-chi-dung-kiem-thu', body: {} })).status, 400);
  assert.equal(h.calls.client, 0);
});

test('Lỗi máy chủ không lộ thông tin nội bộ', async () => {
  const h = setup({ databaseError: { message: 'NOI_BO_KHONG_DUOC_LO' } });
  const response = await h.request({ header: 'bi-mat-chi-dung-kiem-thu' });
  assert.equal(response.status, 500);
  assert.equal((await response.text()).includes('NOI_BO_KHONG_DUOC_LO'), false);
});

for (const status of ['INVALID_ARGUMENT', 'NOT_FOUND']) {
  test('Không xóa token khi lỗi chung ' + status, async () => {
    const h = setup({ devices: [{ token: 'token-thu' }], fcmError: { error: { status } } });
    await h.request({ header: 'bi-mat-chi-dung-kiem-thu' });
    assert.equal(h.calls.deleted.length, 0);
  });
}

test('Dọn token khi FCM xác nhận UNREGISTERED', async () => {
  const h = setup({
    devices: [{ token: 'token-thu' }],
    fcmError: { error: { status: 'NOT_FOUND', details: [
      { '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError', errorCode: 'UNREGISTERED' },
    ] } },
  });
  await h.request({ header: 'bi-mat-chi-dung-kiem-thu' });
  assert.deepEqual(h.calls.deleted, ['token-thu']);
});



test('Payload FCM giữ người nhận và bình luận đích', async () => {
  const h = setup({ devices: [{ token: 'token-thu' }] });
  await h.request({ header: 'bi-mat-chi-dung-kiem-thu', body: {
    id: 'thong-bao', user_id: 'nguoi-nhan-thu', board_id: 'bang-chung',
    card_id: 'the-thu', comment_id: 'binh-luan-dich', type: 'MENTION',
  } });
  assert.equal(h.calls.payloads.length, 1);
  assert.equal(h.calls.payloads[0].message.data.user_id, 'nguoi-nhan-thu');
  assert.equal(h.calls.payloads[0].message.data.comment_id, 'binh-luan-dich');
});
