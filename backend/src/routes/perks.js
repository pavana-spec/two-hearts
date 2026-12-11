import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler, ageFrom } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';
import { canMatch, computeMatch } from '../lib/match.js';
import { blockedIds } from '../lib/safety.js';
import { dayKey, freeSuperLikeLeft, isMale, isPremium, likesLeft, perkPrice, spendCoins, startOfDay } from '../lib/perks.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

async function meWithProfile(req) {
  return prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
}

/** GET /api/perks — everything the app needs to show prices, limits and offers. */
router.get(
  '/perks',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    const p = user.profile;
    const paidPacks = await prisma.payment.count({ where: { userId: user.id, purpose: 'COINS', status: 'PAID' } });
    const blocked = [...(await blockedIds(user.id))];
    const pendingLikes = await prisma.interest.count({
      where: { toUserId: user.id, status: 'PENDING', fromUserId: { notIn: blocked }, fromUser: { status: 'APPROVED' } },
    });
    res.json({
      balance: user.coinBalance,
      premium: { active: isPremium(user), until: user.premiumUntil },
      likesLeft: await likesLeft(prisma, user, p),
      freeLikesPerDay: isMale(p) ? config.freeLikesPerDayMale : null,
      freeSuperLike: await freeSuperLikeLeft(prisma, user),
      prices: {
        reveal: perkPrice('REVEAL', user, p),
        superLike: isMale(p) ? config.superLikePriceMale : 0,
        rewind: perkPrice('REWIND', user, p),
        topPicks: perkPrice('TOP_PICKS', user, p),
      },
      plans: config.premiumPlans,
      gifts: config.gifts,
      likedYou: pendingLikes,
      dailyBonus: {
        coins: config.dailyBonusCoins,
        available: config.dailyBonusCoins > 0 && (!user.lastDailyBonusAt || dayKey(user.lastDailyBonusAt) !== dayKey()),
      },
      firstBuyBonusPercent: paidPacks === 0 ? config.firstPurchaseBonusPercent : 0,
    });
  }),
);

/** POST /api/perks/daily-bonus — free coins once a day (India time). */
router.post(
  '/perks/daily-bonus',
  asyncHandler(async (req, res) => {
    const today = startOfDay();
    const got = await prisma.user.updateMany({
      where: { id: req.user.id, OR: [{ lastDailyBonusAt: null }, { lastDailyBonusAt: { lt: today } }] },
      data: { coinBalance: { increment: config.dailyBonusCoins }, lastDailyBonusAt: new Date() },
    });
    if (got.count === 0) throw new HttpError(409, 'You already collected today’s coins. Come back tomorrow!');
    const user = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.json({ added: config.dailyBonusCoins, balance: user.coinBalance });
  }),
);

/** POST /api/perks/premium { plan: week|month } — Premium paid with coins (extends any active Premium). */
router.post(
  '/perks/premium',
  asyncHandler(async (req, res) => {
    const { plan } = z.object({ plan: z.string() }).parse(req.body);
    const p = config.premiumPlans.find((x) => x.id === plan);
    if (!p) throw new HttpError(400, 'Unknown plan');
    const user = await prisma.user.findUnique({ where: { id: req.user.id } });
    const from = isPremium(user) ? user.premiumUntil : new Date();
    const until = new Date(from.getTime() + p.days * 24 * 3600 * 1000);
    await prisma.$transaction(async (tx) => {
      await spendCoins(tx, req.user.id, p.coins, 'PREMIUM', 'Premium');
      await tx.user.update({ where: { id: req.user.id }, data: { premiumUntil: until } });
    });
    const after = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.json({ premium: { active: true, until }, balance: after.coinBalance });
  }),
);

/** POST /api/perks/rewind — undo the last left swipe (the app brings the card back). */
router.post(
  '/perks/rewind',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    const price = perkPrice('REWIND', user, user.profile);
    await prisma.$transaction((tx) => spendCoins(tx, user.id, price, 'REWIND', 'a rewind'));
    const after = await prisma.user.findUnique({ where: { id: user.id } });
    res.json({ ok: true, charged: price, balance: after.coinBalance });
  }),
);

// ---------- See who liked you ----------

/** A liker shown without revealing who they are. */
function teaser(u) {
  const p = u.profile;
  return { initial: p.fullName.trim()[0]?.toUpperCase() ?? '?', age: ageFrom(p.dateOfBirth), city: p.city, occupation: p.occupation };
}

/** GET /api/likes — people who liked me and are waiting for my answer. Men see them blurred until revealed. */
router.get(
  '/likes',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    const price = perkPrice('REVEAL', user, user.profile);
    const rows = await prisma.interest.findMany({
      where: { toUserId: user.id, status: 'PENDING', fromUser: { status: 'APPROVED' }, fromUserId: { notIn: [...(await blockedIds(user.id))] } },
      include: { fromUser: { include: { profile: true } } },
      orderBy: [{ superLike: 'desc' }, { createdAt: 'desc' }],
    });
    const revealed = new Set(
      (await prisma.likeReveal.findMany({ where: { userId: user.id, targetUserId: { in: rows.map((r) => r.fromUserId) } } })).map((r) => r.targetUserId),
    );
    res.json({
      price,
      likes: rows
        .filter((r) => r.fromUser.profile)
        .map((r) => {
          const open = price === 0 || revealed.has(r.fromUserId);
          return {
            interestId: r.id,
            superLike: r.superLike,
            message: open ? r.message : null,
            createdAt: r.createdAt,
            revealed: open,
            ...(open ? { profile: publicProfile(req, r.fromUser) } : { teaser: teaser(r.fromUser) }),
          };
        }),
    });
  }),
);

/** POST /api/likes/:interestId/reveal — pay to see who this liker is. */
router.post(
  '/likes/:interestId/reveal',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    const like = await prisma.interest.findUnique({ where: { id: req.params.interestId }, include: { fromUser: { include: { profile: true } } } });
    if (!like || like.toUserId !== user.id) throw new HttpError(404, 'Like not found');
    const price = perkPrice('REVEAL', user, user.profile);
    const done = await prisma.likeReveal.findUnique({ where: { userId_targetUserId: { userId: user.id, targetUserId: like.fromUserId } } });
    if (!done) {
      await prisma.$transaction(async (tx) => {
        await spendCoins(tx, user.id, price, 'REVEAL', 'seeing who liked you');
        await tx.likeReveal.create({ data: { userId: user.id, targetUserId: like.fromUserId, coins: price } });
      });
    }
    const after = await prisma.user.findUnique({ where: { id: user.id } });
    res.json({ profile: publicProfile(req, like.fromUser), message: like.message, superLike: like.superLike, balance: after.coinBalance });
  }),
);

// ---------- Daily Top Picks ----------

async function todaysPicks(req, user) {
  const myGender = user.profile.gender;
  const candidates = await prisma.user.findMany({
    where: {
      status: 'APPROVED',
      role: 'USER',
      id: { notIn: [user.id, ...(await blockedIds(user.id))] },
      gotInterests: { none: { fromUserId: user.id } },
      profile: { is: { gender: myGender === 'MALE' ? 'FEMALE' : 'MALE' } },
    },
    include: { profile: true },
    take: 500,
  });
  return candidates
    .filter((u) => canMatch(u.profile))
    .map((u) => ({ u, percent: computeMatch(user.profile, u.profile).percent }))
    .sort((a, b) => b.percent - a.percent || a.u.id.localeCompare(b.u.id))
    .slice(0, config.topPicksCount);
}

/** GET /api/top-picks — today's best vibe matches. Men see them blurred until unlocked for the day. */
router.get(
  '/top-picks',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    if (!canMatch(user.profile)) return res.json({ ready: false, unlocked: false, price: 0, picks: [] });
    const price = perkPrice('TOP_PICKS', user, user.profile);
    const unlocked = price === 0 || Boolean(await prisma.topPicksUnlock.findUnique({ where: { userId_day: { userId: user.id, day: dayKey() } } }));
    const picks = await todaysPicks(req, user);
    res.json({
      ready: true,
      unlocked,
      price,
      picks: picks.map(({ u, percent }) =>
        unlocked ? { percent, profile: publicProfile(req, u) } : { percent, teaser: teaser(u) },
      ),
    });
  }),
);

/** POST /api/top-picks/unlock — unlock today's Top Picks. */
router.post(
  '/top-picks/unlock',
  asyncHandler(async (req, res) => {
    const user = await meWithProfile(req);
    const price = perkPrice('TOP_PICKS', user, user.profile);
    const day = dayKey();
    const done = await prisma.topPicksUnlock.findUnique({ where: { userId_day: { userId: user.id, day } } });
    if (!done && price > 0) {
      await prisma.$transaction(async (tx) => {
        await spendCoins(tx, user.id, price, 'TOP_PICKS', "today's Top Picks");
        await tx.topPicksUnlock.create({ data: { userId: user.id, day, coins: price } });
      });
    }
    const after = await prisma.user.findUnique({ where: { id: user.id } });
    res.json({ unlocked: true, balance: after.coinBalance });
  }),
);

export default router;
