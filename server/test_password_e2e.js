/**
 * 임시 비밀번호 발급(어드민) → 로그인 → 앱에서 변경 (쓰고 버리는 DB, 8098 포트).
 *   node server/test_password_e2e.js
 */
const { Pool } = require('pg');
const { spawn } = require('child_process');
const http = require('http');
const WebSocket = require('ws');

const ADMIN_URL = process.env.TEST_PG_ADMIN || 'postgresql://jiny@localhost:5432/postgres';
const DB = 'tichu_password_e2e';
const PORT = 8098;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;
const check = (label, cond, detail = '') => {
  console.log(`${cond ? '  ok  ' : '  FAIL'} ${label}${!cond && detail ? ` — ${detail}` : ''}`);
  if (!cond) failures++;
};

const req = (method, path, body, cookie) => new Promise((resolve, reject) => {
  const data = body ? new URLSearchParams(body).toString() : null;
  const r = http.request({
    host: 'localhost', port: PORT, path, method,
    headers: {
      ...(cookie ? { Cookie: cookie } : {}),
      ...(data ? { 'Content-Type': 'application/x-www-form-urlencoded', 'Content-Length': Buffer.byteLength(data) } : {}),
    },
  }, (res) => {
    const chunks = [];
    res.on('data', (c) => chunks.push(c));
    res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, body: Buffer.concat(chunks).toString('utf8') }));
  });
  r.on('error', reject);
  if (data) r.write(data);
  r.end();
});

// 메시지 하나를 보내고 기다리는 타입의 답을 받는다.
function client() {
  const ws = new WebSocket(`ws://localhost:${PORT}`);
  const waiting = [];
  ws.on('message', (raw) => {
    const msg = JSON.parse(raw);
    const i = waiting.findIndex((w) => w.types.includes(msg.type));
    if (i >= 0) waiting.splice(i, 1)[0].resolve(msg);
  });
  const opened = new Promise((r, j) => { ws.on('open', r); ws.on('error', j); });
  return {
    ws,
    async ask(msg, ...types) {
      await opened;
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error(`no ${types} for ${msg.type}`)), 8000);
        waiting.push({ types, resolve: (m) => { clearTimeout(timer); resolve(m); } });
        ws.send(JSON.stringify(msg));
      });
    },
  };
}

const login = async (password) => {
  const c = client();
  const r = await c.ask({ type: 'login', username: 'lost_user', password }, 'login_success', 'login_error');
  return { c, ok: r.type === 'login_success' };
};

async function main() {
  const admin = new Pool({ connectionString: ADMIN_URL });
  await admin.query(`DROP DATABASE IF EXISTS ${DB}`);
  await admin.query(`CREATE DATABASE ${DB}`);
  const dbUrl = ADMIN_URL.replace(/\/postgres$/, `/${DB}`);
  const pool = new Pool({ connectionString: dbUrl });
  const srv = spawn('node', ['server.js'], { cwd: __dirname, env: { ...process.env, PORT: String(PORT), DATABASE_URL: dbUrl }, stdio: ['ignore', 'pipe', 'pipe'] });
  let log = '';
  srv.stdout.on('data', (d) => { log += d; });
  srv.stderr.on('data', (d) => { log += d; });
  for (let i = 0; i < 100 && !/listening|running|8098/i.test(log); i++) await sleep(200);
  await sleep(800);

  try {
    const bcrypt = require(require.resolve('bcrypt', { paths: [__dirname] }));
    await pool.query(
      `INSERT INTO admin_accounts (username, password) VALUES ('pw_admin', $1) ON CONFLICT (username) DO UPDATE SET password = EXCLUDED.password`,
      [await bcrypt.hash('adminpass1!', 4)],
    );
    const reg = await client().ask({ type: 'register', username: 'lost_user', password: 'firstpass', nickname: '까먹음' }, 'register_result');
    check('가입', reg.success, JSON.stringify(reg));

    const path = `/tc-backstage/users/${encodeURIComponent('까먹음')}/reset-password`;
    check('로그인 안 한 어드민 요청은 막는다', (await req('POST', path, {})).status === 302);
    check('막혔으니 원래 비밀번호 그대로', (await login('firstpass')).ok);

    const al = await req('POST', '/tc-backstage/login', { username: 'pw_admin', password: 'adminpass1!' });
    const cookie = (al.headers['set-cookie'] || [])[0]?.split(';')[0];
    const detail = await req('GET', `/tc-backstage/users/${encodeURIComponent('까먹음')}`, null, cookie);
    check('유저 상세에 발급 버튼', detail.body.includes('임시 비밀번호 발급'));
    const page = await req('POST', path, {}, cookie);
    const temp = (page.body.match(/user-select:all">([a-z0-9]{10})</) || [])[1];
    check('임시 비밀번호가 화면에 나온다', page.status === 200 && !!temp, `status=${page.status}`);
    check('서버 로그에는 남지 않는다', !!temp && !log.includes(temp));

    check('옛 비밀번호는 거절', !(await login('firstpass')).ok);
    const { c, ok } = await login(temp);
    check('임시 비밀번호로 로그인', ok);

    const change = (currentPassword, newPassword) =>
      c.ask({ type: 'change_password', currentPassword, newPassword }, 'change_password_result');
    check('현재 비밀번호가 틀리면 거절', (await change('wrong', 'brandnew1')).success === false);
    check('너무 짧으면 거절', (await change(temp, '12')).success === false);
    check('변경', (await change(temp, 'brandnew1')).success === true);
    check('새 비밀번호로 로그인', (await login('brandnew1')).ok);
    check('임시 비밀번호는 더 못 쓴다', !(await login(temp)).ok);

    const anon = await client().ask({ type: 'change_password', currentPassword: 'a', newPassword: 'abcdef' }, 'change_password_result', 'error');
    check('로그인 없이는 변경 불가', anon.success !== true);

    // ── 로그인 전 분실 요청 ──
    const ask = (msg) => client().ask({ type: 'recovery_request', ...msg }, 'recovery_request_result');
    await pool.query(`UPDATE tc_users SET fcm_token = 'tok-original', device_model = 'SM-TEST' WHERE username = 'lost_user'`);
    const base = { username: 'lost_user', nickname: '까먹음', replyEmail: 'me@example.com', message: '<b>도와줘</b>' };
    check('메일 형식이 아니면 거절', (await ask({ ...base, replyEmail: 'nope' })).success === false);
    check('분실 요청 접수', (await ask({ ...base, deviceInfo: { fcmToken: 'tok-original', deviceModel: 'SM-TEST', devicePlatform: 'android' } })).success === true);
    check('없는 아이디도 같은 답', (await ask({ ...base, username: 'ghost' })).success === true);
    const acct = (await pool.query(`SELECT fcm_token, device_model FROM tc_users WHERE username = 'lost_user'`)).rows[0];
    check('계정 정보는 건드리지 않는다', acct.fcm_token === 'tok-original' && acct.device_model === 'SM-TEST');
    const list = await req('GET', '/tc-backstage/recovery', null, cookie);
    check('어드민에 일치 표시', list.status === 200 && list.body.includes('일치') && list.body.includes('me@example.com'));
    check('토큰 값은 화면에 없다', !list.body.includes('tok-original'));
    check('본문은 태그가 아니라 글자로', list.body.includes('&lt;b&gt;도와줘') && !list.body.includes('<b>도와줘'));
    check('계정 없는 요청 표시', list.body.includes('이 아이디의 계정이 없습니다'));
    const id = (await pool.query(`SELECT id FROM tc_recovery_requests WHERE username = 'lost_user'`)).rows[0].id;
    await req('POST', `/tc-backstage/recovery/${id}/done`, {}, cookie);
    const done = (await pool.query('SELECT status, reply_email, ip, fcm_token FROM tc_recovery_requests WHERE id = $1', [id])).rows[0];
    check('처리하면 개인정보를 지운다', done.status === 'done' && !done.reply_email && !done.ip && !done.fcm_token);
    await ask(base);
    check('같은 곳에서 계속 보내면 막는다', (await ask(base)).success === false);
  } catch (e) {
    check('예외 없이 끝난다', false, e.message);
  } finally {
    srv.kill();
    await pool.end();
    await sleep(500);
    await admin.query(`DROP DATABASE IF EXISTS ${DB}`);
    await admin.end();
  }
  if (failures) console.log(log.split('\n').slice(-25).join('\n'));
  process.exit(failures ? 1 : 0);
}
main().catch((e) => { console.error(e); process.exit(1); });
