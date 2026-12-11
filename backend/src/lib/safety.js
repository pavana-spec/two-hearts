import crypto from 'node:crypto';
import { config } from '../config.js';
import { prisma } from './prisma.js';

/** Everyone I blocked or who blocked me: these people never see each other. */
export async function blockedIds(userId) {
  const rows = await prisma.block.findMany({
    where: { OR: [{ userId }, { blockedId: userId }] },
    select: { userId: true, blockedId: true },
  });
  return new Set(rows.map((r) => (r.userId === userId ? r.blockedId : r.userId)));
}

export async function isBlocked(a, b) {
  const row = await prisma.block.findFirst({
    where: { OR: [{ userId: a, blockedId: b }, { userId: b, blockedId: a }] },
  });
  return Boolean(row);
}

// Blurred photo links hide the real picture id (encrypted), so the clear photo can't be fetched.
const key = crypto.createHash('sha256').update(`blur:${config.jwtSecret}`).digest();

export function blurToken(imageId) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', key, iv);
  const enc = Buffer.concat([c.update(imageId, 'utf8'), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), enc]).toString('base64url');
}

export function imageIdFromBlurToken(token) {
  try {
    const buf = Buffer.from(token, 'base64url');
    const d = crypto.createDecipheriv('aes-256-gcm', key, buf.subarray(0, 12));
    d.setAuthTag(buf.subarray(12, 28));
    return Buffer.concat([d.update(buf.subarray(28)), d.final()]).toString('utf8');
  } catch {
    return null;
  }
}

/** "/api/images/<id>" → "/api/images/b/<token>" */
export function blurredPath(path) {
  const id = path?.startsWith('/api/images/') ? path.slice('/api/images/'.length) : null;
  return id ? `/api/images/b/${blurToken(id)}` : null;
}
