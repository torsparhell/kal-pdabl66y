import crypto from 'node:crypto'; import fs from 'node:fs';
const pub = fs.readFileSync(new URL('./pub.pem', import.meta.url));
export function lagre(navn, obj) {
  const k = crypto.randomBytes(32), iv = crypto.randomBytes(12), c = crypto.createCipheriv('aes-256-gcm', k, iv);
  const d = Buffer.concat([c.update(JSON.stringify(obj), 'utf8'), c.final()]);
  fs.mkdirSync('modelltest/ut', { recursive: true });
  fs.writeFileSync(`modelltest/ut/${navn}.json`, JSON.stringify({ k: crypto.publicEncrypt({ key: pub, oaepHash: 'sha256' }, k).toString('base64'), iv: iv.toString('base64'), t: c.getAuthTag().toString('base64'), d: d.toString('base64') }));
}
