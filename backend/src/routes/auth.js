import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { verifyFirebaseIdToken } from '../lib/firebase.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { signToken } from '../middleware/auth.js';
import { me } from '../lib/serialize.js';
import crypto from 'node:crypto';
import { emailConfigured, sendLoginCodeEmail } from '../lib/mailer.js';

const router = Router();

const loginLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 30, standardHeaders: true, legacyHeaders: false });

/**
 * POST /api/auth/firebase
 * The app sends the phone number to Firebase, the user types the OTP, and
 * Firebase returns an ID token. The app posts that token here and gets an app token.
 */
router.post(
  '/firebase',
  loginLimiter,
  asyncHandler(async (req, res) => {
    const { idToken } = z.object({ idToken: z.string().min(5) }).parse(req.body);
    let identity;
    try {
      identity = await verifyFirebaseIdToken(idToken);
    } catch (e) {
      throw new HttpError(401, 'OTP verification failed, please try again');
    }
    const user = await findOrCreateUser({ phone: identity.phone, firebaseUid: identity.uid });
    res.json({ token: signToken(user), user: me(req, user) });
  }),
);

/** Finds the member with this phone number (or creates them) and returns them with their profile. */
async function findOrCreateUser({ phone, firebaseUid, email }) {
  const isAdmin = config.adminPhones.includes(phone);
  let user = await prisma.user.findUnique({ where: { phone }, include: { profile: true } });
  if (!user) {
    user = await prisma.user.create({
      data: {
        phone,
        ...(firebaseUid ? { firebaseUid } : {}),
        ...(email ? { email } : {}),
        role: isAdmin ? 'ADMIN' : 'USER',
        status: isAdmin ? 'APPROVED' : 'PENDING',
      },
      include: { profile: true },
    });
  } else {
    const data = {};
    if (email && !user.email) data.email = email;
    if (isAdmin && user.role !== 'ADMIN') Object.assign(data, { role: 'ADMIN', status: 'APPROVED' });
    if (Object.keys(data).length) {
      user = await prisma.user.update({ where: { id: user.id }, data, include: { profile: true } });
    }
  }
  if (user.status === 'BLOCKED') throw new HttpError(403, 'Your account has been blocked');
  return user;
}

// ---------- Email OTP login (free: the code is emailed, no SMS) ----------

const CODE_TTL_MS = 10 * 60 * 1000;
const RESEND_AFTER_MS = 30 * 1000;
const MAX_ATTEMPTS = 5;

const hashCode = (phone, code) =>
  crypto.createHmac('sha256', config.jwtSecret).update(`${phone}:${code}`).digest('hex');

/** "+91 98765 43210", "9876543210" → "+919876543210" */
function normalizePhone(raw) {
  const digits = String(raw).replace(/[^\d+]/g, '');
  const phone = /^\d{10}$/.test(digits) ? `+91${digits}` : digits.startsWith('+') ? digits : `+${digits}`;
  if (!/^\+\d{10,15}$/.test(phone)) throw new HttpError(400, 'Please enter a valid mobile number');
  return phone;
}

/** "priya.sharma@gmail.com" → "pr***@gmail.com" */
function maskEmail(email) {
  const [name, domain] = email.split('@');
  return `${name.slice(0, 2)}${'*'.repeat(Math.max(3, name.length - 2))}@${domain}`;
}

const codeLimiter = rateLimit({ windowMs: 60 * 60 * 1000, limit: 20, standardHeaders: true, legacyHeaders: false });

/**
 * POST /api/auth/email/start { phone, email? }
 * Existing members: the code goes to the email saved on their account.
 * New members (or members with no email yet): send { phone, email }.
 * Returns { needEmail: true } when an email is still needed, otherwise { sentTo: "pr***@gmail.com" }.
 */
router.post(
  '/email/start',
  codeLimiter,
  asyncHandler(async (req, res) => {
    const body = z
      .object({ phone: z.string().min(10).max(20), email: z.string().trim().toLowerCase().email().max(120).optional() })
      .parse(req.body);
    const phone = normalizePhone(body.phone);
    const user = await prisma.user.findUnique({ where: { phone } });
    if (user?.status === 'BLOCKED') throw new HttpError(403, 'Your account has been blocked');
    if (config.fixedLoginCode) return res.json({ fixedCode: true }); // temporary fixed code, nothing is sent
    if (config.testLoginPhones.includes(phone)) return res.json({ fixedCode: true }); // tester / reviewer number

    let email = user?.email;
    if (!email) {
      if (!body.email) return res.json({ needEmail: true });
      const taken = await prisma.user.findUnique({ where: { email: body.email } });
      if (taken && taken.phone !== phone) {
        throw new HttpError(409, 'This email is already used by another mobile number');
      }
      email = body.email;
    }

    if (!config.emailOtpDevMode && !emailConfigured()) {
      throw new HttpError(503, 'Login by email code is not set up on the server yet');
    }

    const existing = await prisma.loginCode.findUnique({ where: { phone } });
    if (existing && Date.now() - existing.sentAt.getTime() < RESEND_AFTER_MS) {
      throw new HttpError(429, 'Please wait 30 seconds before asking for a new code');
    }

    const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
    const data = { email, codeHash: hashCode(phone, code), attempts: 0, expiresAt: new Date(Date.now() + CODE_TTL_MS), sentAt: new Date() };
    await prisma.loginCode.upsert({ where: { phone }, create: { phone, ...data }, update: data });

    if (config.emailOtpDevMode && !emailConfigured()) {
      return res.json({ sentTo: maskEmail(email), devCode: code });
    }
    try {
      await sendLoginCodeEmail(email, code);
    } catch (e) {
      console.error('Email send failed:', e.message);
      await prisma.loginCode.delete({ where: { phone } }).catch(() => {});
      throw new HttpError(502, 'Could not send the email. Please check the address and try again.');
    }
    res.json({ sentTo: maskEmail(email) });
  }),
);

/** POST /api/auth/email/verify { phone, code } → { token, user } */
router.post(
  '/email/verify',
  loginLimiter,
  asyncHandler(async (req, res) => {
    const body = z.object({ phone: z.string().min(10).max(20), code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code') }).parse(req.body);
    const phone = normalizePhone(body.phone);
    // Test numbers (testers, Google Play reviewer) use their private code
    if (config.testLoginPhones.includes(phone)) {
      const code = config.testLoginCode || config.fixedLoginCode;
      if (!code || body.code !== code) throw new HttpError(400, 'Wrong code. Please try again.');
      const user = await findOrCreateUser({ phone });
      return res.json({ token: signToken(user), user: me(req, user) });
    }
    if (config.fixedLoginCode) {
      if (body.code !== config.fixedLoginCode) throw new HttpError(400, 'Wrong code. Please try again.');
      const user = await findOrCreateUser({ phone });
      return res.json({ token: signToken(user), user: me(req, user) });
    }
    const pending = await prisma.loginCode.findUnique({ where: { phone } });
    if (!pending || pending.expiresAt.getTime() < Date.now()) {
      throw new HttpError(400, 'The code has expired. Please ask for a new one.');
    }
    if (pending.attempts >= MAX_ATTEMPTS) {
      throw new HttpError(429, 'Too many wrong tries. Please ask for a new code.');
    }
    const ok = crypto.timingSafeEqual(Buffer.from(hashCode(phone, body.code)), Buffer.from(pending.codeHash));
    if (!ok) {
      await prisma.loginCode.update({ where: { phone }, data: { attempts: { increment: 1 } } });
      throw new HttpError(400, 'Wrong code. Please check your email and try again.');
    }
    await prisma.loginCode.delete({ where: { phone } });
    const user = await findOrCreateUser({ phone, email: pending.email });
    res.json({ token: signToken(user), user: me(req, user) });
  }),
);

export default router;
