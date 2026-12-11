import { Router } from 'express';
import crypto from 'node:crypto';
import multer from 'multer';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth } from '../middleware/auth.js';
import { me } from '../lib/serialize.js';
import { emailConfigured, sendWorkEmailCode } from '../lib/mailer.js';
import sharp from 'sharp';
import { imageIdFromBlurToken } from '../lib/safety.js';
import { assertClearPhoto } from '../lib/photoQuality.js';

export const MAX_PHOTOS = 6;
const imagePath = (id) => `/api/images/${id}`;
const imageIdFrom = (url) => (url?.startsWith('/api/images/') ? url.slice('/api/images/'.length) : null);

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (['image/jpeg', 'image/png', 'image/webp'].includes(file.mimetype)) cb(null, true);
    else cb(new HttpError(400, 'Photo must be JPG, PNG or WebP'));
  },
});

// ---------- Public image files ----------
export const images = Router();

/** GET /api/images/b/:token — a heavily blurred copy for private photos (the real id stays hidden). */
images.get(
  '/b/:token',
  asyncHandler(async (req, res) => {
    const id = imageIdFromBlurToken(req.params.token);
    const img = id && (await prisma.image.findUnique({ where: { id } }));
    if (!img) throw new HttpError(404, 'Not found');
    const out = await sharp(Buffer.from(img.data)).rotate().resize(32).blur(4).resize(480).jpeg({ quality: 55 }).toBuffer();
    res.set('Content-Type', 'image/jpeg');
    res.set('Cache-Control', 'public, max-age=86400');
    res.send(out);
  }),
);

/** GET /api/images/:id — the picture itself (ids are random and unguessable). */
images.get(
  '/:id',
  asyncHandler(async (req, res) => {
    const img = await prisma.image.findUnique({ where: { id: req.params.id } });
    if (!img) throw new HttpError(404, 'Not found');
    res.set('Content-Type', img.mime);
    res.set('Cache-Control', 'public, max-age=31536000, immutable');
    res.send(Buffer.from(img.data));
  }),
);

// ---------- My photos ----------
export const photos = Router();
photos.use(requireAuth);

async function myAccount(req) {
  const user = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
  return me(req, user);
}

async function needProfile(req) {
  const profile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
  if (!profile) throw new HttpError(400, 'Fill in your profile before adding photos');
  return profile;
}

async function saveImage(req) {
  if (!req.file) throw new HttpError(400, 'Choose a photo to upload');
  await assertClearPhoto(req.file.buffer); // too small, blurry or blank photos are refused
  const img = await prisma.image.create({ data: { userId: req.user.id, mime: req.file.mimetype, data: req.file.buffer } });
  return imagePath(img.id);
}

/** Deletes a stored picture unless it is still used as the profile picture or in the gallery. */
async function dropIfUnused(userId, url) {
  const id = imageIdFrom(url);
  if (!id) return;
  const p = await prisma.profile.findUnique({ where: { userId } });
  if (p && (p.photoUrl === url || p.photos.includes(url))) return;
  await prisma.image.deleteMany({ where: { id, userId } });
}

/** POST /api/me/photos — add a photo to my gallery (field "photo"). The first one also becomes my profile picture. */
photos.post(
  '/photos',
  upload.single('photo'),
  asyncHandler(async (req, res) => {
    const profile = await needProfile(req);
    if (profile.photos.length >= MAX_PHOTOS) throw new HttpError(400, `You can add up to ${MAX_PHOTOS} photos`);
    const url = await saveImage(req);
    await prisma.profile.update({
      where: { userId: req.user.id },
      data: { photos: [...profile.photos, url], ...(profile.photoUrl ? {} : { photoUrl: url }) },
    });
    res.status(201).json(await myAccount(req));
  }),
);

/** DELETE /api/me/photos?url=/api/images/<id> — remove a gallery photo. */
photos.delete(
  '/photos',
  asyncHandler(async (req, res) => {
    const { url } = z.object({ url: z.string().min(5) }).parse(req.query);
    const profile = await needProfile(req);
    if (!profile.photos.includes(url)) throw new HttpError(404, 'Photo not found');
    await prisma.profile.update({ where: { userId: req.user.id }, data: { photos: profile.photos.filter((u) => u !== url) } });
    await dropIfUnused(req.user.id, url);
    res.json(await myAccount(req));
  }),
);

/** POST /api/me/photos/primary { url } — use one of my gallery photos as the profile picture. */
photos.post(
  '/photos/primary',
  asyncHandler(async (req, res) => {
    const { url } = z.object({ url: z.string().min(5) }).parse(req.body);
    const profile = await needProfile(req);
    if (!profile.photos.includes(url)) throw new HttpError(404, 'Photo not found');
    const old = profile.photoUrl;
    await prisma.profile.update({ where: { userId: req.user.id }, data: { photoUrl: url } });
    if (old && old !== url) await dropIfUnused(req.user.id, old);
    res.json(await myAccount(req));
  }),
);

/** POST /api/me/photo — set a new profile picture from the camera or gallery (field "photo"). */
photos.post(
  '/photo',
  upload.single('photo'),
  asyncHandler(async (req, res) => {
    const profile = await needProfile(req);
    const url = await saveImage(req);
    await prisma.profile.update({ where: { userId: req.user.id }, data: { photoUrl: url } });
    if (profile.photoUrl) await dropIfUnused(req.user.id, profile.photoUrl);
    res.json(await myAccount(req));
  }),
);

/** PUT /api/me/photo-privacy { private } — blur my photos for people I haven't matched with. */
photos.put(
  '/photo-privacy',
  asyncHandler(async (req, res) => {
    const { private: priv } = z.object({ private: z.boolean() }).parse(req.body);
    await needProfile(req);
    await prisma.profile.update({ where: { userId: req.user.id }, data: { photosPrivate: priv } });
    res.json(await myAccount(req));
  }),
);

// ---------- Selfie verification ----------

export const POSES = [
  'Hold up two fingers (peace sign) next to your face',
  'Touch your nose with one finger',
  'Give a thumbs up next to your face',
  'Put your hand on your head',
  'Cover one eye with your hand',
  'Make an OK sign with your hand',
  'Wave with your hand open',
];

/** GET /api/me/verification — my latest verification and a pose to copy. */
photos.get(
  '/verification',
  asyncHandler(async (req, res) => {
    const last = await prisma.verification.findFirst({ where: { userId: req.user.id }, orderBy: { createdAt: 'desc' } });
    res.json({
      verified: Boolean(req.user.verifiedAt),
      status: req.user.verifiedAt ? 'APPROVED' : last?.status ?? null,
      note: last?.status === 'REJECTED' ? last.note : null,
      pose: POSES[crypto.randomInt(0, POSES.length)],
    });
  }),
);

/** POST /api/me/verification — multipart "photo" (a live selfie) + "pose" it copies. Goes to the admin. */
photos.post(
  '/verification',
  upload.single('photo'),
  asyncHandler(async (req, res) => {
    const { pose } = z.object({ pose: z.string().refine((p) => POSES.includes(p), 'Unknown pose') }).parse(req.body);
    await needProfile(req);
    if (req.user.verifiedAt) throw new HttpError(400, 'You are already verified');
    if (!req.file) throw new HttpError(400, 'Take a selfie first');
    await assertClearPhoto(req.file.buffer);
    const img = await prisma.image.create({ data: { userId: req.user.id, mime: req.file.mimetype, data: req.file.buffer } });
    await prisma.verification.updateMany({ where: { userId: req.user.id, status: 'PENDING' }, data: { status: 'REJECTED', note: 'Replaced by a new selfie' } });
    await prisma.verification.create({ data: { userId: req.user.id, imageId: img.id, pose } });
    res.status(201).json({ status: 'PENDING' });
  }),
);

// ---------- Company email confirmation ----------

// Personal mail providers can't prove where someone works.
const PERSONAL_DOMAINS = new Set([
  'gmail.com', 'googlemail.com', 'yahoo.com', 'yahoo.co.in', 'yahoo.in', 'ymail.com', 'rediffmail.com', 'rediff.com',
  'outlook.com', 'hotmail.com', 'live.com', 'msn.com', 'icloud.com', 'me.com', 'mac.com', 'aol.com', 'proton.me',
  'protonmail.com', 'zoho.com', 'zohomail.in', 'gmx.com', 'mail.com', 'yandex.com', 'tutanota.com',
]);

const CODE_TTL_MS = 10 * 60 * 1000;
const hashCode = (userId, code) => crypto.createHmac('sha256', config.jwtSecret).update(`work:${userId}:${code}`).digest('hex');

/** POST /api/me/work-email { email } — sends a 6-digit code to the company email. */
photos.post(
  '/work-email',
  asyncHandler(async (req, res) => {
    const { email } = z.object({ email: z.string().trim().toLowerCase().email('Enter a valid email').max(120) }).parse(req.body);
    const domain = email.split('@')[1];
    if (PERSONAL_DOMAINS.has(domain)) {
      throw new HttpError(400, 'Please use your company email (not Gmail, Yahoo, Outlook and similar)');
    }
    const existing = await prisma.workEmailCode.findUnique({ where: { userId: req.user.id } });
    if (existing && Date.now() - existing.sentAt.getTime() < 30 * 1000) {
      throw new HttpError(429, 'Please wait 30 seconds before asking for a new code');
    }
    const testMode = !emailConfigured();
    if (testMode && !config.fixedLoginCode && !config.emailOtpDevMode) {
      throw new HttpError(503, 'Email confirmation is not set up on the server yet');
    }
    // Test mode (no email service yet): the code is the same fixed code used for login.
    const code = testMode && config.fixedLoginCode ? config.fixedLoginCode : String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
    const data = { email, codeHash: hashCode(req.user.id, code), attempts: 0, expiresAt: new Date(Date.now() + CODE_TTL_MS), sentAt: new Date() };
    await prisma.workEmailCode.upsert({ where: { userId: req.user.id }, create: { userId: req.user.id, ...data }, update: data });
    if (testMode) return res.json({ sentTo: email, testMode: true, ...(config.fixedLoginCode ? {} : { devCode: code }) });
    try {
      await sendWorkEmailCode(email, code);
    } catch (e) {
      console.error('Work email send failed:', e.message);
      await prisma.workEmailCode.delete({ where: { userId: req.user.id } }).catch(() => {});
      throw new HttpError(502, 'Could not send the email. Please check the address and try again.');
    }
    res.json({ sentTo: email });
  }),
);

/** POST /api/me/work-email/verify { code } */
photos.post(
  '/work-email/verify',
  asyncHandler(async (req, res) => {
    const { code } = z.object({ code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code') }).parse(req.body);
    const pending = await prisma.workEmailCode.findUnique({ where: { userId: req.user.id } });
    if (!pending || pending.expiresAt.getTime() < Date.now()) throw new HttpError(400, 'The code has expired. Please ask for a new one.');
    if (pending.attempts >= 5) throw new HttpError(429, 'Too many wrong tries. Please ask for a new code.');
    const ok = crypto.timingSafeEqual(Buffer.from(hashCode(req.user.id, code)), Buffer.from(pending.codeHash));
    if (!ok) {
      await prisma.workEmailCode.update({ where: { userId: req.user.id }, data: { attempts: { increment: 1 } } });
      throw new HttpError(400, 'Wrong code. Please check your email and try again.');
    }
    await prisma.$transaction([
      prisma.workEmailCode.delete({ where: { userId: req.user.id } }),
      prisma.user.update({ where: { id: req.user.id }, data: { workEmail: pending.email, workEmailVerifiedAt: new Date() } }),
    ]);
    res.json(await myAccount(req));
  }),
);

/** DELETE /api/me/work-email — remove the confirmed company email. */
photos.delete(
  '/work-email',
  asyncHandler(async (req, res) => {
    await prisma.user.update({ where: { id: req.user.id }, data: { workEmail: null, workEmailVerifiedAt: null } });
    res.json(await myAccount(req));
  }),
);
