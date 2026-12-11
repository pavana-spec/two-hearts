import { Router } from 'express';
import { z } from 'zod';
import { deleteAccountCompletely } from '../lib/accounts.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireAdmin } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';

const router = Router();
router.use(requireAuth, requireAdmin);

/** GET /api/admin/stats — counts for the admin dashboard. */
router.get(
  '/stats',
  asyncHandler(async (_req, res) => {
    const [pending, approved, blocked, interests, revenue, coinSales, calls] = await Promise.all([
      prisma.user.count({ where: { role: 'USER', status: 'PENDING', profile: { isNot: null } } }),
      prisma.user.count({ where: { role: 'USER', status: 'APPROVED' } }),
      prisma.user.count({ where: { role: 'USER', status: 'BLOCKED' } }),
      prisma.interest.count(),
      prisma.payment.aggregate({ where: { status: 'PAID' }, _sum: { amountPaise: true } }),
      prisma.payment.aggregate({ where: { status: 'PAID', purpose: 'COINS' }, _sum: { amountPaise: true }, _count: true }),
      prisma.call.aggregate({ where: { status: 'ENDED' }, _sum: { durationSeconds: true, coinsCharged: true }, _count: true }),
    ]);
    const paidUnlocks = await prisma.payment.count({ where: { status: 'PAID', purpose: 'CONTACT_UNLOCK' } });
    const matches = await prisma.matchUnlock.aggregate({ _count: true, _sum: { coins: true } });
    res.json({
      pending,
      approved,
      blocked,
      interests,
      paidUnlocks,
      revenueInr: (revenue._sum.amountPaise || 0) / 100,
      coinSalesInr: (coinSales._sum.amountPaise || 0) / 100,
      calls: calls._count,
      callMinutes: Math.round((calls._sum.durationSeconds || 0) / 60),
      coinsSpentOnCalls: calls._sum.coinsCharged || 0,
      matchUnlocks: matches._count,
      coinsSpentOnMatches: matches._sum.coins || 0,
      ...(await extraStats()),
    });
  }),
);

/** Paid features, chats, safety queues and reward cash-outs. */
async function extraStats() {
  const [spends, chats, premium, reports, verifications, payouts] = await Promise.all([
    prisma.coinSpend.groupBy({ by: ['kind'], _sum: { coins: true }, _count: true }),
    prisma.chatUnlock.aggregate({ _sum: { coins: true }, _count: true }),
    prisma.user.count({ where: { premiumUntil: { gt: new Date() } } }),
    prisma.report.count({ where: { status: 'OPEN' } }),
    prisma.verification.count({ where: { status: 'PENDING' } }),
    prisma.payout.aggregate({ where: { status: 'REQUESTED' }, _sum: { amountInr: true }, _count: true }),
  ]);
  const coinsSpentOn = Object.fromEntries(spends.map((g) => [g.kind, g._sum.coins || 0]));
  coinsSpentOn.CHAT = chats._sum.coins || 0;
  return {
    coinsSpentOn, // { SUPER_LIKE, REVEAL, REWIND, TOP_PICKS, GIFT, PREMIUM, CHAT }
    premiumMembers: premium,
    openReports: reports,
    pendingVerifications: verifications,
    pendingPayouts: payouts._count,
    pendingPayoutInr: payouts._sum.amountInr || 0,
  };
}

const withUser = async (req, ids) => {
  const users = await prisma.user.findMany({ where: { id: { in: [...new Set(ids)] } }, include: { profile: true } });
  return Object.fromEntries(users.map((u) => [u.id, { ...(publicProfile(req, u, { includePhone: true }) ?? {}), userId: u.id, phone: u.phone, status: u.status }]));
};

/** GET /api/admin/reports?status=OPEN|RESOLVED */
router.get(
  '/reports',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['OPEN', 'RESOLVED']).default('OPEN') }).parse(req.query);
    const rows = await prisma.report.findMany({ where: { status }, orderBy: { createdAt: 'desc' }, take: 200 });
    const people = await withUser(req, rows.flatMap((r) => [r.reporterId, r.reportedId]));
    const counts = await prisma.report.groupBy({ by: ['reportedId'], where: { reportedId: { in: rows.map((r) => r.reportedId) } }, _count: true });
    const timesReported = Object.fromEntries(counts.map((c) => [c.reportedId, c._count]));
    res.json(rows.map((r) => ({ ...r, reporter: people[r.reporterId], reported: people[r.reportedId], timesReported: timesReported[r.reportedId] ?? 1 })));
  }),
);

/** PATCH /api/admin/reports/:id { status: RESOLVED } */
router.patch(
  '/reports/:id',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['OPEN', 'RESOLVED']) }).parse(req.body);
    res.json(await prisma.report.update({ where: { id: req.params.id }, data: { status } }));
  }),
);

/** GET /api/admin/verifications?status=PENDING — selfies to review next to the profile photo. */
router.get(
  '/verifications',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['PENDING', 'APPROVED', 'REJECTED']).default('PENDING') }).parse(req.query);
    const rows = await prisma.verification.findMany({ where: { status }, orderBy: { createdAt: 'asc' }, take: 100 });
    const people = await withUser(req, rows.map((r) => r.userId));
    const base = `${req.protocol}://${req.get('host')}`;
    res.json(rows.map((r) => ({ id: r.id, pose: r.pose, status: r.status, createdAt: r.createdAt, selfieUrl: `${base}/api/images/${r.imageId}`, member: people[r.userId] })));
  }),
);

/** PATCH /api/admin/verifications/:id { status: APPROVED|REJECTED, note? } */
router.patch(
  '/verifications/:id',
  asyncHandler(async (req, res) => {
    const { status, note } = z.object({ status: z.enum(['APPROVED', 'REJECTED']), note: z.string().trim().max(200).optional() }).parse(req.body);
    const v = await prisma.verification.findUnique({ where: { id: req.params.id } });
    if (!v) throw new HttpError(404, 'Not found');
    await prisma.$transaction([
      prisma.verification.update({ where: { id: v.id }, data: { status, note: note || null, reviewedAt: new Date() } }),
      prisma.user.update({ where: { id: v.userId }, data: { verifiedAt: status === 'APPROVED' ? new Date() : null } }),
    ]);
    res.json({ ok: true });
  }),
);

/** GET /api/admin/payouts?status=REQUESTED — reward cash-outs to pay by UPI. */
router.get(
  '/payouts',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['REQUESTED', 'PAID', 'REJECTED']).default('REQUESTED') }).parse(req.query);
    const rows = await prisma.payout.findMany({ where: { status }, orderBy: { createdAt: 'asc' }, take: 200 });
    const people = await withUser(req, rows.map((r) => r.userId));
    res.json(rows.map((r) => ({ ...r, member: people[r.userId] })));
  }),
);

/** PATCH /api/admin/payouts/:id { status: PAID|REJECTED, note? } — rejecting gives the points back. */
router.patch(
  '/payouts/:id',
  asyncHandler(async (req, res) => {
    const { status, note } = z.object({ status: z.enum(['PAID', 'REJECTED']), note: z.string().trim().max(200).optional() }).parse(req.body);
    const p = await prisma.payout.findUnique({ where: { id: req.params.id } });
    if (!p) throw new HttpError(404, 'Not found');
    if (p.status !== 'REQUESTED') throw new HttpError(409, 'This request was already handled');
    await prisma.$transaction([
      prisma.payout.update({ where: { id: p.id }, data: { status, note: note || null, paidAt: status === 'PAID' ? new Date() : null } }),
      ...(status === 'REJECTED' ? [prisma.user.update({ where: { id: p.userId }, data: { rewardPoints: { increment: p.points } } })] : []),
    ]);
    res.json({ ok: true });
  }),
);

/**
 * DELETE /api/admin/users/:id/photos?url=… — remove a bad photo (profile picture or gallery).
 * Without a profile picture the member is asked to add a new one next time they open the app.
 */
router.delete(
  '/users/:id/photos',
  asyncHandler(async (req, res) => {
    const { url } = z.object({ url: z.string().min(5) }).parse(req.query);
    const path = url.startsWith('http') ? new URL(url).pathname : url;
    const profile = await prisma.profile.findUnique({ where: { userId: req.params.id } });
    if (!profile) throw new HttpError(404, 'Profile not found');
    if (profile.photoUrl !== path && !profile.photos.includes(path)) throw new HttpError(404, 'Photo not found');
    const photos = profile.photos.filter((u) => u !== path);
    await prisma.profile.update({
      where: { userId: profile.userId },
      data: { photos, photoUrl: profile.photoUrl === path ? (photos[0] ?? null) : profile.photoUrl },
    });
    const id = path.startsWith('/api/images/') ? path.slice('/api/images/'.length) : null;
    if (id) await prisma.image.deleteMany({ where: { id, userId: profile.userId } });
    res.json({ removed: true });
  }),
);

/** GET /api/admin/users?status=PENDING|APPROVED|BLOCKED&q= */
router.get(
  '/users',
  asyncHandler(async (req, res) => {
    const { status, q } = z
      .object({
        status: z.enum(['PENDING', 'APPROVED', 'BLOCKED']).optional(),
        q: z.string().trim().max(80).optional(),
      })
      .parse(req.query);
    const users = await prisma.user.findMany({
      where: {
        role: 'USER',
        status,
        ...(q && /^[+\d\s]{4,}$/.test(q) ? { phone: { contains: q.replace(/\s/g, '') } } : {}),
        profile: q && !/^[+\d\s]{4,}$/.test(q)
          ? {
              is: {
                OR: [
                  { fullName: { contains: q, mode: 'insensitive' } },
                  { occupation: { contains: q, mode: 'insensitive' } },
                  { city: { contains: q, mode: 'insensitive' } },
                ],
              },
            }
          : { isNot: null },
      },
      include: { profile: true },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    res.json(
      users.map((u) => ({
        ...publicProfile(req, u, { includePhone: true }),
        status: u.status,
        createdAt: u.createdAt,
      })),
    );
  }),
);

/** PATCH /api/admin/users/:id/status { status } — approve, block or move back to pending. */
router.patch(
  '/users/:id/status',
  asyncHandler(async (req, res) => {
    const { status } = z.object({ status: z.enum(['PENDING', 'APPROVED', 'BLOCKED']) }).parse(req.body);
    const user = await prisma.user.findUnique({ where: { id: req.params.id } });
    if (!user || user.role !== 'USER') throw new HttpError(404, 'User not found');
    const updated = await prisma.user.update({ where: { id: user.id }, data: { status } });
    res.json({ id: updated.id, status: updated.status });
  }),
);

/** GET /api/admin/account?phone= — any account by mobile number, even without a profile. */
router.get(
  '/account',
  asyncHandler(async (req, res) => {
    const { phone } = z.object({ phone: z.string().trim().min(4).max(20) }).parse(req.query);
    const digits = phone.replace(/\D/g, '').slice(-10);
    const users = await prisma.user.findMany({
      where: { phone: { endsWith: digits } },
      include: { profile: true, _count: { select: { sentInterests: true, gotInterests: true, payments: true, callsMade: true, callsReceived: true } } },
    });
    res.json(
      users.map((u) => ({
        id: u.id,
        phone: u.phone,
        role: u.role,
        status: u.status,
        name: u.profile?.fullName ?? null,
        photos: u.profile?.photos.length ?? 0,
        createdAt: u.createdAt,
        counts: u._count,
      })),
    );
  }),
);

/**
 * DELETE /api/admin/users/:id — permanently deletes a member and everything linked
 * to them (profile, photos, interests, calls, payments, unlocks). Admin accounts can't be deleted.
 */
router.delete(
  '/users/:id',
  asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.params.id } });
    if (!user) throw new HttpError(404, 'Account not found');
    if (user.role === 'ADMIN' || user.id === req.user.id) throw new HttpError(400, 'Admin accounts cannot be deleted');
    await deleteAccountCompletely(user);
    res.json({ deleted: true, phone: user.phone });
  }),
);

/** GET /api/admin/deletion-requests — requests sent from the public "delete my account" web page. */
router.get(
  '/deletion-requests',
  asyncHandler(async (_req, res) => {
    const list = await prisma.deletionRequest.findMany({ where: { status: 'OPEN' }, orderBy: { createdAt: 'desc' }, take: 100 });
    const users = await prisma.user.findMany({ where: { phone: { in: list.map((r) => r.phone) } }, include: { profile: true } });
    res.json(
      list.map((r) => {
        const u = users.find((x) => x.phone === r.phone);
        return { ...r, account: u ? { id: u.id, name: u.profile?.fullName ?? null, email: u.email } : null };
      }),
    );
  }),
);

/** POST /api/admin/deletion-requests/:id { action: "DELETE" | "DISMISS" } */
router.post(
  '/deletion-requests/:id',
  asyncHandler(async (req, res) => {
    const { action } = z.object({ action: z.enum(['DELETE', 'DISMISS']) }).parse(req.body);
    const r = await prisma.deletionRequest.findUnique({ where: { id: req.params.id } });
    if (!r || r.status !== 'OPEN') throw new HttpError(404, 'Request not found');
    if (action === 'DELETE') {
      const user = await prisma.user.findUnique({ where: { phone: r.phone } });
      if (user?.role === 'ADMIN') throw new HttpError(400, 'Admin accounts cannot be deleted');
      if (user) await deleteAccountCompletely(user);
    }
    await prisma.deletionRequest.update({ where: { id: r.id }, data: { status: action === 'DELETE' ? 'DONE' : 'DISMISSED', doneAt: new Date() } });
    res.json({ ok: true });
  }),
);

export default router;
