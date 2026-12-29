'use strict';

/**
 * Operator-replaceable app images: the background behind the lobby and the
 * splash. The app ships its own copies; a row here overrides them for everyone,
 * deleting the row goes back to the bundled art.
 *
 * Stored in Postgres rather than MinIO: two small files, and this way the
 * feature needs no extra configuration and both blue/green containers agree.
 */

const crypto = require('crypto');
const sharp = require('sharp');
const { getAppAssetManifestRows, getAppAssetByHash, setAppAsset } = require('./db/database');

const KINDS = ['background', 'splash'];
const MAX_WIDTH = 1440;
const MAX_HEIGHT = 3200;
const MAX_UPLOAD_BYTES = 5 * 1024 * 1024;

// Re-encoded so whatever the operator uploads reaches phones as one modest WebP
// with no EXIF.
async function saveAppImage(kind, buffer) {
  if (!KINDS.includes(kind)) throw new Error('unknown_kind');
  const data = await sharp(buffer, { limitInputPixels: 40e6 })
    .rotate()
    .resize({ width: MAX_WIDTH, height: MAX_HEIGHT, fit: 'inside', withoutEnlargement: true })
    .webp({ quality: 85 })
    .toBuffer();
  const meta = await sharp(data).metadata();
  const hash = crypto.createHash('sha256').update(data).digest('hex').slice(0, 24);
  await setAppAsset({ kind, data, hash, width: meta.width, height: meta.height });
  return { hash, width: meta.width, height: meta.height, bytes: data.length };
}

// { background: {hash, path} | null, splash: ... }
async function buildManifest() {
  const rows = await getAppAssetManifestRows();
  const manifest = {};
  for (const kind of KINDS) {
    const row = rows.find((r) => r.kind === kind);
    manifest[kind] = row ? { hash: row.hash, path: `/app-assets/${kind}/${row.hash}` } : null;
  }
  return manifest;
}

// Public, unauthenticated: the splash is wanted before anyone logs in.
async function handleAppAssetRequest(req, res, pathname) {
  const cors = { 'Access-Control-Allow-Origin': '*' };
  try {
    if (pathname === '/app-assets/manifest') {
      const body = JSON.stringify(await buildManifest());
      res.writeHead(200, { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      return res.end(body);
    }
    const match = pathname.match(/^\/app-assets\/(background|splash)\/([0-9a-f]{24})$/);
    const row = match && await getAppAssetByHash(match[1], match[2]);
    if (!row) {
      res.writeHead(404, cors);
      return res.end();
    }
    // The hash is in the URL, so a replaced image is a new URL.
    res.writeHead(200, {
      ...cors,
      'Content-Type': 'image/webp',
      'Content-Length': row.data.length,
      'Cache-Control': 'public, max-age=31536000, immutable',
    });
    return res.end(row.data);
  } catch (err) {
    console.error('[app-assets]', err.message);
    res.writeHead(500, cors);
    return res.end();
  }
}

// One image from a multipart admin form.
function readImageUpload(req) {
  const Busboy = require('busboy');
  return new Promise((resolve, reject) => {
    let bb;
    try {
      bb = Busboy({ headers: req.headers, limits: { files: 1, fileSize: MAX_UPLOAD_BYTES } });
    } catch (e) { return reject(e); }
    const chunks = [];
    let tooLarge = false;
    bb.on('file', (_name, stream) => {
      stream.on('data', (d) => chunks.push(d));
      stream.on('limit', () => { tooLarge = true; });
    });
    bb.on('error', reject);
    bb.on('close', () => {
      if (tooLarge) return reject(new Error('file_too_large'));
      const buffer = Buffer.concat(chunks);
      return buffer.length ? resolve(buffer) : reject(new Error('no_file'));
    });
    req.pipe(bb);
  });
}

module.exports = { KINDS, saveAppImage, buildManifest, handleAppAssetRequest, readImageUpload };
