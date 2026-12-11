import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';
import { unlockedSet } from '../lib/contact.js';
import { blockedIds } from '../lib/safety.js';
import { config } from '../config.js';
import { freeSuperLikeLeft, isMale, isPremium, likesLeft, perkPrice, spendCoins } from '../lib/perks.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

/** POST /api/interests { toUserId, message? } — send an interest to a profile. */
router.post(
  '/',
  asyncHandler(async (req, res) => {
    const { toUserId, message, superLike } = z
      .object({ toUserId: z.string().min(1), message: z.string().trim().max(300).optional(), superLike: z.boolean().optional() })
      .parse(req.body);
    if (toUserId === req.user.id) throw new HttpError(400, 'You cannot send an interest to yourself');
    const target = await prisma.user.findUnique({ where: { id: toUserId }, include: { profile: true } });
    if (!target || !target.profile || target.status !== 'APPROVED' || target.role !== 'USER') {
      throw new HttpError(404, 'Profile not found');
    }
    if ((await blockedIds(req.user.id)).has(toUserId)) throw new HttpError(404, 'Profile not found');
    const existing = await prisma.interest.findUnique({
      where: { fromUserId_toUserId: { fromUserId: req.user.id, toUserId } },
    });
    if (existing) throw new HttpError(409, 'You already sent an interest to this profile');
    const meUser = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
    // Men without Premium have a daily like limit
    const left = await likesLeft(prisma, meUser, meUser.profile);
    if (left === 0) {
      throw new HttpError(429, `You've used your ${config.freeLikesPerDayMale} free likes for today. Get Premium for unlimited likes.`);
    }
    // Super like: costs coins for men (Premium gets one free a day)
    let superPrice = 0;
    if (superLike && isMale(meUser.profile) && !(await freeSuperLikeLeft(prisma, meUser))) superPrice = config.superLikePriceMale;
    // They already liked me? Then it's a match: both interests become ACCEPTED.
    const theirs = await prisma.interest.findUnique({
      where: { fromUserId_toUserId: { fromUserId: toUserId, toUserId: req.user.id } },
    });
    const matched = theirs?.status === 'PENDING' || theirs?.status === 'ACCEPTED';
    const interest = await prisma.$transaction(async (tx) => {
      if (superPrice > 0) await spendCoins(tx, req.user.id, superPrice, 'SUPER_LIKE', 'a Super Like');
      if (theirs?.status === 'PENDING') await tx.interest.update({ where: { id: theirs.id }, data: { status: 'ACCEPTED' } });
      return tx.interest.create({
        data: { fromUserId: req.user.id, toUserId, message: message || null, superLike: Boolean(superLike), ...(matched ? { status: 'ACCEPTED' } : {}) },
      });
    });
    res.status(201).json({ ...interest, matched, ...(matched ? { profile: publicProfile(req, target, { revealPhotos: true }) } : {}) });
  }),
);

/** GET /api/interests?type=received|sent */
router.get(
  '/',
  asyncHandler(async (req, res) => {
    const type = req.query.type === 'sent' ? 'sent' : 'received';
    const rows = await prisma.interest.findMany({
      where: type === 'sent' ? { fromUserId: req.user.id } : { toUserId: req.user.id },
      include: {
        fromUser: { include: { profile: true } },
        toUser: { include: { profile: true } },
      },
      orderBy: { createdAt: 'desc' },
    });
    const blocked = await blockedIds(req.user.id);
    let hidden = new Set();
    if (type === 'received') {
      const meUser = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
      if (perkPrice('REVEAL', meUser, meUser.profile) > 0) {
        const revealed = new Set(
          (await prisma.likeReveal.findMany({ where: { userId: req.user.id } })).map((r) => r.targetUserId),
        );
        hidden = new Set(rows.filter((i) => i.status === 'PENDING' && !revealed.has(i.fromUserId)).map((i) => i.id));
      }
    }
    const unlocked = await unlockedSet(
      req.user.id,
      rows.map((i) => (type === 'sent' ? i.toUserId : i.fromUserId)),
    );
    res.json(
      rows
        .map((i) => {
          const other = type === 'sent' ? i.toUser : i.fromUser;
          if (!other.profile || other.status === 'BLOCKED' || hidden.has(i.id) || blocked.has(other.id)) return null;
          return {
            id: i.id,
            status: i.status,
            message: i.message,
            superLike: i.superLike,
            createdAt: i.createdAt,
            profile: publicProfile(req, other, { includePhone: unlocked.has(other.id), revealPhotos: i.status === 'ACCEPTED' }),
          };
        })
        .filter(Boolean),
    );
  }),
);

/** PATCH /api/interests/:id { status: ACCEPTED|DECLINED } — only the person who received it. */
router.patch(
  '/:id',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['ACCEPTED', 'DECLINED']) }).parse(req.body);
    const interest = await prisma.interest.findUnique({ where: { id: req.params.id } });
    if (!interest || interest.toUserId !== req.user.id) throw new HttpError(404, 'Interest not found');
    const updated = await prisma.interest.update({ where: { id: interest.id }, data: { status } });
    res.json(updated);
  }),
);

export default router;
