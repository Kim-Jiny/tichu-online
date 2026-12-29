/**
 * 어드민 앱 이미지 업로드 → 앱이 받는 manifest·이미지 → 되돌리기 (쓰고 버리는 DB, 8097 포트).
 *   node server/test_app_assets_e2e.js
 */
const { Pool } = require('pg');
const { spawn } = require('child_process');
const http = require('http');
const sharp = require('sharp');

const ADMIN_URL = process.env.TEST_PG_ADMIN || 'postgresql://jiny@localhost:5432/postgres';
const DB = 'tichu_app_assets_e2e';
const PORT = 8097;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;
const check = (label, cond, detail = '') => {
  console.log(`${cond ? '  ok  ' : '  FAIL'} ${label}${!cond && detail ? ` — ${detail}` : ''}`);
  if (!cond) failures++;
};

const req = (method, path, { data, type, cookie } = {}) => new Promise((resolve, reject) => {
  const r = http.request({
    host: 'localhost', port: PORT, path, method,
    headers: {
      ...(cookie ? { Cookie: cookie } : {}),
      ...(data ? { 'Content-Type': type, 'Content-Length': data.length } : {}),
    },
  }, (res) => {
    const chunks = [];
    res.on('data', (c) => chunks.push(c));
    res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, body: Buffer.concat(chunks) }));
  });
  r.on('error', reject);
  if (data) r.write(data);
  r.end();
});

const multipart = (file, mime) => {
  const b = 'xxBOUNDARYxx';
  return {
    type: `multipart/form-data; boundary=${b}`,
    data: Buffer.concat([
      Buffer.from(`--${b}\r\nContent-Disposition: form-data; name="image"; filename="a"\r\nContent-Type: ${mime}\r\n\r\n`),
      file,
      Buffer.from(`\r\n--${b}--\r\n`),
    ]),
  };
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
  for (let i = 0; i < 100 && !/listening|running|8097/i.test(log); i++) await sleep(200);
  await sleep(1500);

  const manifest = async () => JSON.parse((await req('GET', '/app-assets/manifest')).body.toString());
  try {
    const bcrypt = require(require.resolve('bcrypt', { paths: [__dirname] }));
    await pool.query(
      `INSERT INTO admin_accounts (username, password) VALUES ('img_admin', $1) ON CONFLICT (username) DO UPDATE SET password = EXCLUDED.password`,
      [await bcrypt.hash('adminpass1!', 4)],
    );
    let m = await manifest();
    check('처음엔 기본 이미지', m.background === null && m.splash === null, JSON.stringify(m));

    const png = await sharp({ create: { width: 2000, height: 4000, channels: 3, background: '#e8562a' } }).png().toBuffer();
    const upload = (kind, file, mime, cookie) =>
      req('POST', `/tc-backstage/app-images/${kind}`, { ...multipart(file, mime), cookie });

    await upload('background', png, 'image/png');
    check('로그인 없이는 못 올린다', (await manifest()).background === null);

    const al = await req('POST', '/tc-backstage/login', {
      data: Buffer.from('username=img_admin&password=adminpass1!'), type: 'application/x-www-form-urlencoded',
    });
    const cookie = (al.headers['set-cookie'] || [])[0]?.split(';')[0];

    const saved = await upload('background', png, 'image/png', cookie);
    check('업로드', saved.status === 302 && saved.headers.location.endsWith('m=saved'), saved.headers.location);
    m = await manifest();
    check('배경만 바뀐다', !!m.background && m.splash === null, JSON.stringify(m));
    const img = await req('GET', m.background.path);
    const meta = await sharp(img.body).metadata();
    check('WebP 로 줄여서 내려 준다', meta.format === 'webp' && meta.width <= 1440 && meta.height <= 3200, `${meta.format} ${meta.width}x${meta.height}`);
    check('오래 캐시해도 된다', /immutable/.test(img.headers['cache-control']));
    const first = m.background.hash;

    const bad = await upload('background', Buffer.from('not an image'), 'image/png', cookie);
    check('이미지가 아니면 거절', bad.headers.location.endsWith('m=bad_image'), bad.headers.location);
    check('거절되면 그대로', (await manifest()).background.hash === first);

    const big = await upload('background', Buffer.alloc(6 * 1024 * 1024), 'image/png', cookie);
    check('5MB 넘으면 거절', big.headers.location.endsWith('m=file_too_large'), big.headers.location);

    const png2 = await sharp({ create: { width: 800, height: 800, channels: 3, background: '#1f8f6a' } }).png().toBuffer();
    await upload('background', png2, 'image/png', cookie);
    check('바꾸면 주소가 달라진다', (await manifest()).background.hash !== first);
    check('옛 주소는 사라진다', (await req('GET', `/app-assets/background/${first}`)).status === 404);
    check('이상한 경로는 404', (await req('GET', '/app-assets/background/../../etc')).status === 404);

    const page = await req('GET', '/tc-backstage/app-images', { cookie });
    check('어드민 화면', page.status === 200 && page.body.toString().includes('기본 이미지로 되돌리기'));
    await req('POST', '/tc-backstage/app-images/background/reset', { cookie, data: Buffer.from('x=1'), type: 'application/x-www-form-urlencoded' });
    check('되돌리면 기본 이미지', (await manifest()).background === null);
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
