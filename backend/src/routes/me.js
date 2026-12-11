import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { INTERESTS, PARTNER_QUESTIONS, VIBE_QUESTIONS } from '../lib/match.js';
import { deleteAccountCompletely } from '../lib/accounts.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler, ageFrom } from '../lib/http.js';
import { requireAuth } from '../middleware/auth.js';
import { me } from '../lib/serialize.js';

const router = Router();
router.use(requireAuth);

const text = (max) => z.string().trim().min(1).max(max);
const optionalText = (max) =>
  z
    .string()
    .trim()
    .max(max)
    .optional()
    .nullable()
    .transform((v) => (v ? v : null));

export const profileSchema = z
  .object({
    fullName: text(100),
    gender: z.enum(['MALE', 'FEMALE']),
    dateOfBirth: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD'),
    caste: text(60),
    subCaste: optionalText(60),
    occupation: text(80),
    education: optionalText(100),
    city: text(60),
    state: optionalText(60),
    heightCm: z.coerce.number().int().min(100).max(250).optional().nullable(),
    familyDescription: text(2000),
    about: optionalText(1000),
    interests: z
      .array(z.enum(INTERESTS))
      .min(3, 'Pick at least 3 interests')
      .max(10, 'Pick up to 10 interests')
      .transform((a) => [...new Set(a)]),
    vibe: z.object(
      Object.fromEntries(
        VIBE_QUESTIONS.map((q) => {
          const answer = z.enum(q.options, { required_error: `Answer: ${q.question}` });
          return [q.id, q.required === false ? answer.optional() : answer];
        }),
      ),
      { required_error: 'Please answer the vibe questions' },
    ),
    // Ideal partner: any number of answers per question; nothing picked = any
    partnerPrefs: z
      .object(
        Object.fromEntries(
          PARTNER_QUESTIONS.map((q) => [q.id, z.array(z.enum(q.options)).optional().transform((a) => [...new Set(a || [])])]),
        ),
      )
      .optional()
      .nullable(),
  })
  .superRefine((p, ctx) => {
    const dob = new Date(`${p.dateOfBirth}T00:00:00Z`);
    if (Number.isNaN(dob.getTime())) {
      ctx.addIssue({ code: 'custom', path: ['dateOfBirth'], message: 'Invalid date' });
      return;
    }
    const age = ageFrom(dob);
    const min = p.gender === 'MALE' ? config.minAgeMale : config.minAgeFemale;
    if (age < min) {
      ctx.addIssue({ code: 'custom', path: ['dateOfBirth'], message: `Minimum age is ${min}` });
    }
    if (age > 100) ctx.addIssue({ code: 'custom', path: ['dateOfBirth'], message: 'Please check the date of birth' });
  });

/** GET /api/me/match-options — interests and vibe questions for the profile form. */
router.get('/match-options', (_req, res) => {
  res.json({
    interests: INTERESTS,
    vibeQuestions: VIBE_QUESTIONS.map(({ id, question, options, group }) => ({ id, question, options, group: group || 'vibe' })),
    partnerQuestions: PARTNER_QUESTIONS,
  });
});

/** GET /api/me — the signed-in account and profile. */
router.get(
  '/',
  asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
    res.json(me(req, user));
  }),
);

/** PUT /api/me/profile — create or update the profile (sign-up details). */
router.put(
  '/profile',
  asyncHandler(async (req, res) => {
    const data = profileSchema.parse(req.body);
    const values = {
      ...data,
      dateOfBirth: new Date(`${data.dateOfBirth}T00:00:00Z`),
      partnerPrefs: data.partnerPrefs ?? undefined, // not sent (older app) = keep what was saved
    };
    await prisma.profile.upsert({
      where: { userId: req.user.id },
      create: { ...values, userId: req.user.id },
      update: values,
    });
    // When approval is switched off, a completed profile goes live straight away.
    if (!config.requireApproval && req.user.status === 'PENDING') {
      await prisma.user.update({ where: { id: req.user.id }, data: { status: 'APPROVED' } });
    }
    const user = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
    res.json(me(req, user));
  }),
);

/**
 * DELETE /api/me { confirm: "DELETE" } — delete my own account and all my data, now.
 * Coins, reward points, chats and photos cannot be recovered.
 */
router.delete(
  '/',
  asyncHandler(async (req, res) => {
    z.object({ confirm: z.literal('DELETE', { errorMap: () => ({ message: 'Type DELETE to confirm' }) }) }).parse(req.body);
    const user = await prisma.user.findUnique({ where: { id: req.user.id } });
    if (!user) throw new HttpError(404, 'Account not found');
    if (user.role === 'ADMIN') throw new HttpError(400, 'Admin accounts cannot be deleted from the app');
    await deleteAccountCompletely(user);
    res.json({ deleted: true });
  }),
);

export default router;
