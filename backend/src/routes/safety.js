import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';

const router = Router();
router.use(requireAuth);

async function target(req, id) {
  if (id === req.user.id) throw new HttpError(400, "You can't do that to yourself");
  const u = await prisma.user.findUnique({ where: { id }, include: { profile: true } });
  if (!u || u.role !== 'USER') throw new HttpError(404, 'Member not found');
  return u;
}

/** POST /api/blocks { userId } — block someone: neither of you will see the other again. */
router.post(
  '/blocks',
  asyncHandler(async (req, res) => {
    const { userId } = z.object({ userId: z.string().min(1) }).parse(req.body);
    await target(req, userId);
    await prisma.block.upsert({
      where: { userId_blockedId: { userId: req.user.id, blockedId: userId } },
      create: { userId: req.user.id, blockedId: userId },
      update: {},
    });
    res.status(201).json({ blocked: true });
  }),
);

/** GET /api/blocks — people I blocked. */
router.get(
  '/blocks',
  asyncHandler(async (req, res) => {
    const rows = await prisma.block.findMany({ where: { userId: req.user.id }, orderBy: { createdAt: 'desc' } });
    const users = await prisma.user.findMany({ where: { id: { in: rows.map((r) => r.blockedId) } }, include: { profile: true } });
    res.json(users.filter((u) => u.profile).map((u) => publicProfile(req, u)));
  }),
);

/** DELETE /api/blocks/:userId — unblock. */
router.delete(
  '/blocks/:userId',
  asyncHandler(async (req, res) => {
    await prisma.block.deleteMany({ where: { userId: req.user.id, blockedId: req.params.userId } });
    res.json({ blocked: false });
  }),
);

export const REPORT_REASONS = ['Fake profile', 'Rude or abusive', 'Asking for money', 'Inappropriate photos', 'Harassment', 'Underage', 'Other'];

/** POST /api/reports { userId, reason, details? } — report someone to the admin (also blocks them). */
router.post(
  '/reports',
  asyncHandler(async (req, res) => {
    const { userId, reason, details } = z
      .object({ userId: z.string().min(1), reason: z.enum(REPORT_REASONS), details: z.string().trim().max(1000).optional() })
      .parse(req.body);
    await target(req, userId);
    await prisma.$transaction([
      prisma.report.create({ data: { reporterId: req.user.id, reportedId: userId, reason, details: details || null } }),
      prisma.block.upsert({
        where: { userId_blockedId: { userId: req.user.id, blockedId: userId } },
        create: { userId: req.user.id, blockedId: userId },
        update: {},
      }),
    ]);
    res.status(201).json({ reported: true, blocked: true });
  }),
);

// ---------- Gift rewards (women) ----------

/** GET /api/rewards — my reward points, what they are worth, and my cash-out requests. */
router.get(
  '/rewards',
  asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.user.id } });
    const [payouts, gifts] = await Promise.all([
      prisma.payout.findMany({ where: { userId: user.id }, orderBy: { createdAt: 'desc' }, take: 50 }),
      prisma.message.findMany({ where: { toUserId: user.id, rewardPoints: { gt: 0 } }, orderBy: { createdAt: 'desc' }, take: 50 }),
    ]);
    const senders = await prisma.profile.findMany({ where: { userId: { in: [...new Set(gifts.map((g) => g.fromUserId))] } } });
    const nameOf = Object.fromEntries(senders.map((p) => [p.userId, p.fullName.split(' ')[0]]));
    res.json({
      points: user.rewardPoints,
      rupeesPerPoint: config.rupeesPerRewardPoint,
      minPoints: config.minCashoutPoints,
      sharePercent: config.giftRewardPercent,
      earned: gifts.map((g) => ({ text: g.text, points: g.rewardPoints, from: nameOf[g.fromUserId] ?? 'Someone', createdAt: g.createdAt })),
      payouts: payouts.map((p) => ({ id: p.id, points: p.points, amountInr: p.amountInr, upiId: p.upiId, status: p.status, note: p.note, createdAt: p.createdAt, paidAt: p.paidAt })),
    });
  }),
);

/** POST /api/rewards/cashout { points, upiId } — ask the admin to pay points to a UPI ID. Points are held right away. */
router.post(
  '/rewards/cashout',
  asyncHandler(async (req, res) => {
    const { points, upiId } = z
      .object({
        points: z.number().int().min(config.minCashoutPoints, `Minimum is ${config.minCashoutPoints} points`),
        upiId: z.string().trim().regex(/^[\w.\-]{2,64}@[a-zA-Z]{2,32}$/, 'Enter a valid UPI ID, e.g. name@okaxis'),
      })
      .parse(req.body);
    const payout = await prisma.$transaction(async (tx) => {
      const took = await tx.user.updateMany({ where: { id: req.user.id, rewardPoints: { gte: points } }, data: { rewardPoints: { decrement: points } } });
      if (took.count === 0) throw new HttpError(400, "You don't have that many points");
      return tx.payout.create({ data: { userId: req.user.id, points, amountInr: Math.floor(points * config.rupeesPerRewardPoint), upiId } });
    });
    res.status(201).json({ id: payout.id, status: payout.status, amountInr: payout.amountInr });
  }),
);

export default router;
