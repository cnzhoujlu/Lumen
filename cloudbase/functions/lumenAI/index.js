'use strict';

// Controlled AI proxy. The only place the provider key exists is the
// DEEPSEEK_API_KEY environment variable of this function. Never return it,
// log it, or place it in client code.

const ENV = process.env.TCB_ENV || process.env.SCF_NAMESPACE || 'kronoszhou-mobile-d1dfj9f083db8d';
const AUTH_BASE = `https://${ENV}.api.tcloudbasegateway.com`;
const DEEPSEEK_URL = 'https://api.deepseek.com/chat/completions';
const MODEL = 'deepseek-flash';

function parseBody(event) {
  let body = event.body ?? event;
  if (typeof body === 'string') {
    try { return JSON.parse(body); } catch (_) {}
    try { return JSON.parse(Buffer.from(body, 'base64').toString('utf8')); } catch (_) {}
  }
  return body || {};
}

function allowedIds() {
  return String(process.env.LUMEN_AI_ALLOWED_USER_IDS || '')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean);
}

exports.main = async (event) => {
  const apiKey = process.env.DEEPSEEK_API_KEY;
  if (!apiKey) return { error: 'server_config', message: 'AI 服务尚未配置' };

  const headers = event.headers || {};
  const body = parseBody(event);
  const rawAuth = headers.authorization || headers.Authorization || event.authorization || body.accessToken || '';
  const token = String(rawAuth).replace(/^Bearer\s+/i, '');
  if (!token) return { error: 'unauthorized', message: '请先登录' };

  try {
    const me = await fetch(`${AUTH_BASE}/auth/v1/user/me`, {
      headers: { authorization: `Bearer ${token}`, 'x-device-id': 'lumen-ai-proxy' }
    });
    if (!me.ok) return { error: 'unauthorized', message: '登录凭证无效' };
    const profile = await me.json();
    const uid = String(profile?.sub || profile?.uid || '');
    if (!allowedIds().includes(uid)) {
      return { error: 'forbidden', message: '当前账号没有 AI 权限' };
    }

    if (!Array.isArray(body.messages) || body.messages.length === 0) {
      return { error: 'bad_request', message: '缺少 messages' };
    }
    const serialized = JSON.stringify(body.messages);
    if (serialized.length > 12 * 1024 * 1024) {
      return { error: 'too_large', message: '图片或文本过大' };
    }

    const response = await fetch(DEEPSEEK_URL, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${apiKey}`,
        'content-type': 'application/json'
      },
      body: JSON.stringify({
        model: MODEL,
        messages: body.messages,
        temperature: typeof body.temperature === 'number' ? body.temperature : 0.1,
        stream: false
      })
    });
    const text = await response.text();
    if (!response.ok) {
      return { error: 'upstream', status: response.status, message: text.slice(0, 500) };
    }
    return JSON.parse(text);
  } catch (error) {
    return { error: 'proxy_failed', message: String(error?.message || error) };
  }
};
