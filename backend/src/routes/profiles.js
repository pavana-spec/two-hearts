import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler, dobRangeForAges } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';
import { blockedIds } from '../lib/safety.js';
import { contactPriceFor } from '../lib/contact.js';
import { canMatch, computeMatch, fitsType, matchLabel, matchPriceFor, matchSummary } from '../lib/match.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

const searchSchema = z.object({
  occupation: z.string().trim().max(80).optional(),
  caste: z.string().trim().max(60).optional(),
  city: z.string().trim().max(60).optional(),
  gender: z.enum(['MALE', 'FEMALE', 'ANY']).optional(),
  minAge: z.coerce.number().int().min(18).max(100).optional(),
  maxAge: z.coerce.number().int().min(18).max(100).optional(),
  // Swipe deck: leave out people I already liked
  fresh: z.enum(['1', 'true']).optional(),
  // Only members with a verified selfie
  verified: z.enum(['1', 'true']).optional(),
  // Only people who fit my ideal-partner choices
  myType: z.enum(['1', 'true']).optional(),
  page: z.coerce.number().int().min(1).default(1),
  pageSize: z.coerce.number().int().min(1).max(50).default(20),
});

const contains = (v) => (v ? { contains: v, mode: 'insensitive' } : undefined);

/**
 * GET /api/profiles?occupation=&caste=&city=&gender=&minAge=&maxAge=&page=
 * Shows approved profiles. By default a member sees the opposite gender.
 */
router.get(
  '/',
  asyncHandler(async (req, res) => {
    const q = searchSchema.parse(req.query);
    const myProfile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
    let gender = q.gender;
    if (!gender && myProfile) gender = myProfile.gender === 'MALE' ? 'FEMALE' : 'MALE';
    const dob = dobRangeForAges(q.minAge, q.maxAge);
    const blocked = [...(await blockedIds(req.user.id))];

    const where = {
      status: 'APPROVED',
      role: 'USER',
      id: { notIn: [req.user.id, ...blocked] },
      ...(q.verified ? { verifiedAt: { not: null } } : {}),
      ...(q.fresh ? { gotInterests: { none: { fromUserId: req.user.id } } } : {}),
      profile: {
        is: {
          occupation: contains(q.occupation),
          caste: contains(q.caste),
          city: contains(q.city),
          gender: gender && gender !== 'ANY' ? gender : undefined,
          dateOfBirth: Object.keys(dob).length ? dob : undefined,
        },
      },
    };
    const prefs = myProfile?.partnerPrefs;
    const hasPrefs = Boolean(prefs && Object.values(prefs).some((v) => Array.isArray(v) && v.length));
    let total;
    let users;
    if (q.myType && hasPrefs) {
      // Preferences live in JSON answers, so filter here (newest 500 members)
      const all = await prisma.user.findMany({ where, include: { profile: true }, orderBy: { createdAt: 'desc' }, take: 500 });
      const fit = all.filter((u) => fitsType(prefs, u.profile?.vibe));
      total = fit.length;
      users = fit.slice((q.page - 1) * q.pageSize, q.page * q.pageSize);
    } else {
      [total, users] = await Promise.all([
        prisma.user.count({ where }),
        prisma.user.findMany({
          where,
          include: { profile: true },
          orderBy: { createdAt: 'desc' },
          skip: (q.page - 1) * q.pageSize,
          take: q.pageSize,
        }),
      ]);
    }
    // Vibe match: shown on cards once unlocked (or for everyone when it is free for this member)
    const free = myProfile && matchPriceFor(myProfile.gender) === 0;
    const unlocked = new Set(
      (
        await prisma.matchUnlock.findMany({
          where: { userId: req.user.id, targetUserId: { in: users.map((u) => u.id) } },
          select: { targetUserId: true },
        })
      ).map((m) => m.targetUserId),
    );
    // Men who super-liked me show first with a star
    const superLikers = new Set(
      (
        await prisma.interest.findMany({
          where: { toUserId: req.user.id, superLike: true, status: 'PENDING', fromUserId: { in: users.map((u) => u.id) } },
          select: { fromUserId: true },
        })
      ).map((i) => i.fromUserId),
    );
    const results = users.map((u) => {
      const p = publicProfile(req, u);
      if (superLikers.has(u.id)) p.superLikedMe = true;
      if (hasPrefs && fitsType(prefs, u.profile.vibe)) p.fitsMyType = true;
      const ready = canMatch(myProfile) && canMatch(u.profile);
      const open = ready && (free || unlocked.has(u.id));
      p.match = { available: ready, unlocked: open, ...(open ? { percent: computeMatch(myProfile, u.profile).percent } : {}) };
      return p;
    });
    // Super likes first, then people who fit my type
    results.sort(
      (a, b) =>
        Number(Boolean(b.superLikedMe)) - Number(Boolean(a.superLikedMe)) ||
        Number(Boolean(b.fitsMyType)) - Number(Boolean(a.fitsMyType)),
    );
    res.json({ total, page: q.page, pageSize: q.pageSize, results });
  }),
);

/** GET /api/profiles/occupations — occupations in use, most common first (for quick search chips). */
router.get(
  '/occupations',
  asyncHandler(async (req, res) => {
    const { gender: g } = z.object({ gender: z.enum(['MALE', 'FEMALE', 'ANY']).optional() }).parse(req.query);
    const myProfile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
    let gender = g;
    if (!gender && myProfile) gender = myProfile.gender === 'MALE' ? 'FEMALE' : 'MALE';
    const rows = await prisma.profile.groupBy({
      by: ['occupation'],
      where: {
        user: { status: 'APPROVED', role: 'USER' },
        userId: { not: req.user.id },
        gender: gender && gender !== 'ANY' ? gender : undefined,
      },
      _count: { occupation: true },
      orderBy: { _count: { occupation: 'desc' } },
      take: 20,
    });
    res.json(rows.map((r) => ({ occupation: r.occupation, count: r._count.occupation })));
  }),
);

/** GET /api/profiles/:userId — one profile. The phone shows only after an interest is accepted. */
router.get(
  '/:userId',
  asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.params.userId }, include: { profile: true } });
    const isAdmin = req.user.role === 'ADMIN';
    if (!user || !user.profile || (!isAdmin && (user.status !== 'APPROVED' || user.role !== 'USER'))) {
      throw new HttpError(404, 'Profile not found');
    }
    if (!isAdmin && (await blockedIds(req.user.id)).has(user.id)) throw new HttpError(404, 'Profile not found');
    const interests = await prisma.interest.findMany({
      where: {
        OR: [
          { fromUserId: req.user.id, toUserId: user.id },
          { fromUserId: user.id, toUserId: req.user.id },
        ],
      },
    });
    const sent = interests.find((i) => i.fromUserId === req.user.id) || null;
    const received = interests.find((i) => i.toUserId === req.user.id) || null;
    const connected = interests.some((i) => i.status === 'ACCEPTED');
    // Phone numbers are never shared by accepting an interest. They show only
    // after the viewer unlocks them (paid for men by default), or to admins.
    const unlock = await prisma.contactUnlock.findUnique({
      where: { userId_targetUserId: { userId: req.user.id, targetUserId: user.id } },
    });
    const viewer = await prisma.profile.findUnique({ where: { userId: req.user.id }, select: { partnerPrefs: true } });
    res.json({
      ...publicProfile(req, user, { includePhone: Boolean(unlock) || isAdmin, revealPhotos: connected }),
      fitsMyType: fitsType(viewer?.partnerPrefs, user.profile.vibe),
      interest: {
        sent: sent && { id: sent.id, status: sent.status },
        received: received && { id: received.id, status: received.status },
        connected,
      },
      match: await matchInfo(req.user.id, user, { create: true }),
      contact: {
        unlocked: Boolean(unlock),
        canUnlock: connected,
        price: await contactPriceFor(req.user.id),
        currency: 'INR',
      },
    });
  }),
);

/** Vibe match block for a profile page: locked (with price) or the full result. */
async function matchInfo(viewerId, other, { create = false } = {}) {
  const myProfile = await prisma.profile.findUnique({ where: { userId: viewerId } });
  const price = myProfile ? matchPriceFor(myProfile.gender) : 0;
  if (!canMatch(myProfile)) return { available: false, reason: 'ADD_YOURS', price };
  if (!canMatch(other.profile)) return { available: false, reason: 'THEIRS_MISSING', price };
  let unlock = await prisma.matchUnlock.findUnique({
    where: { userId_targetUserId: { userId: viewerId, targetUserId: other.id } },
  });
  if (!unlock && price === 0 && create) {
    unlock = await prisma.matchUnlock.create({ data: { userId: viewerId, targetUserId: other.id, coins: 0 } });
  }
  if (!unlock && price > 0) return { available: true, unlocked: false, price };
  const result = computeMatch(myProfile, other.profile);
  let summary = unlock?.summary;
  if (unlock && !summary) {
    summary = await matchSummary(result, myProfile, other.profile);
    await prisma.matchUnlock.update({ where: { id: unlock.id }, data: { summary } });
  }
  return { available: true, unlocked: true, price, ...result, label: matchLabel(result.percent), summary: summary || null };
}

/**
 * POST /api/profiles/:userId/match — pay coins (once) to see the vibe match.
 * 402 when the balance is too low. Free members get it at no cost.
 */
router.post(
  '/:userId/match',
  asyncHandler(async (req, res) => {
    const other = await prisma.user.findUnique({ where: { id: req.params.userId }, include: { profile: true } });
    if (!other || !other.profile || other.status !== 'APPROVED' || other.role !== 'USER' || other.id === req.user.id) {
      throw new HttpError(404, 'Profile not found');
    }
    const myProfile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
    if (!canMatch(myProfile)) throw new HttpError(400, 'Add your interests and vibe to your profile first');
    if (!canMatch(other.profile)) throw new HttpError(400, 'This member has not added their interests yet');
    const price = matchPriceFor(myProfile.gender);
    const existing = await prisma.matchUnlock.findUnique({
      where: { userId_targetUserId: { userId: req.user.id, targetUserId: other.id } },
    });
    if (!existing) {
      if (price > 0) {
        await prisma.$transaction(async (tx) => {
          // Only charge if the balance is enough (guards against double taps)
          const paid = await tx.user.updateMany({
            where: { id: req.user.id, coinBalance: { gte: price } },
            data: { coinBalance: { decrement: price } },
          });
          if (paid.count === 0) throw new HttpError(402, `You need ${price} coins to see this match. Please buy coins.`);
          await tx.matchUnlock.create({ data: { userId: req.user.id, targetUserId: other.id, coins: price } });
        });
      } else {
        await prisma.matchUnlock.create({ data: { userId: req.user.id, targetUserId: other.id, coins: 0 } });
      }
    }
    const me = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.json({ match: await matchInfo(req.user.id, other), balance: me.coinBalance });
  }),
);

export default router;
