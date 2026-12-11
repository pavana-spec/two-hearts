import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { publicProfile } from '../lib/serialize.js';
import { spendCoins } from '../lib/perks.js';
import { blockedIds } from '../lib/safety.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

/** Coins this member pays to unlock chat with one person (women chat free). */
export const chatPriceFor = (gender) => (gender === 'FEMALE' ? config.chatPriceFemale : config.chatPriceMale);

/** People I'm matched with: an interest between us was accepted (either direction). */
async function matchedIds(userId) {
  const rows = await prisma.interest.findMany({
    where: { status: 'ACCEPTED', OR: [{ fromUserId: userId }, { toUserId: userId }] },
    select: { fromUserId: true, toUserId: true },
  });
  const blocked = await blockedIds(userId);
  return new Set(rows.map((r) => (r.fromUserId === userId ? r.toUserId : r.fromUserId)).filter((id) => !blocked.has(id)));
}

async function chatAccess(req, otherId) {
  const myProfile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
  const price = chatPriceFor(myProfile?.gender);
  const unlocked =
    price === 0 ||
    Boolean(await prisma.chatUnlock.findUnique({ where: { userId_targetUserId: { userId: req.user.id, targetUserId: otherId } } }));
  return { price, unlocked };
}

async function otherMember(req) {
  const other = await prisma.user.findUnique({ where: { id: req.params.userId }, include: { profile: true } });
  if (!other || !other.profile || other.status !== 'APPROVED' || other.id === req.user.id) throw new HttpError(404, 'Member not found');
  if (!(await matchedIds(req.user.id)).has(other.id)) {
    throw new HttpError(403, 'You can chat once you both like each other');
  }
  return other;
}

const pairWhere = (a, b) => ({
  OR: [
    { fromUserId: a, toUserId: b },
    { fromUserId: b, toUserId: a },
  ],
});

/** GET /api/chats — my matches with the last message and unread count, newest first. */
router.get(
  '/',
  asyncHandler(async (req, res) => {
    const ids = [...(await matchedIds(req.user.id))];
    const users = await prisma.user.findMany({ where: { id: { in: ids }, status: 'APPROVED' }, include: { profile: true } });
    const myProfile = await prisma.profile.findUnique({ where: { userId: req.user.id } });
    const price = chatPriceFor(myProfile?.gender);
    const unlocks = new Set(
      (await prisma.chatUnlock.findMany({ where: { userId: req.user.id, targetUserId: { in: ids } } })).map((u) => u.targetUserId),
    );
    const rows = await Promise.all(
      users
        .filter((u) => u.profile)
        .map(async (u) => {
          const unlocked = price === 0 || unlocks.has(u.id);
          const [last, unread] = await Promise.all([
            prisma.message.findFirst({ where: pairWhere(req.user.id, u.id), orderBy: { createdAt: 'desc' } }),
            prisma.message.count({ where: { fromUserId: u.id, toUserId: req.user.id, readAt: null } }),
          ]);
          return {
            profile: publicProfile(req, u, { revealPhotos: true }),
            unlocked,
            price,
            unread,
            // Locked chats show that a message is waiting, not what it says
            lastMessage: last ? { text: unlocked ? last.text : null, fromMe: last.fromUserId === req.user.id, createdAt: last.createdAt } : null,
          };
        }),
    );
    rows.sort((a, b) => new Date(b.lastMessage?.createdAt ?? 0) - new Date(a.lastMessage?.createdAt ?? 0));
    res.json(rows);
  }),
);

/** GET /api/chats/:userId?after=<ISO time> — messages (oldest first). Marks theirs as read. */
router.get(
  '/:userId',
  asyncHandler(async (req, res) => {
    const other = await otherMember(req);
    const { after } = z.object({ after: z.string().datetime().optional() }).parse(req.query);
    const access = await chatAccess(req, other.id);
    const waiting = await prisma.message.count({ where: { fromUserId: other.id, toUserId: req.user.id, readAt: null } });
    if (!access.unlocked) {
      return res.json({ profile: publicProfile(req, other, { revealPhotos: true }), ...access, waiting, messages: [] });
    }
    const messages = await prisma.message.findMany({
      where: { ...pairWhere(req.user.id, other.id), ...(after ? { createdAt: { gt: new Date(after) } } : {}) },
      orderBy: { createdAt: 'asc' },
      take: 500,
    });
    if (waiting) {
      await prisma.message.updateMany({ where: { fromUserId: other.id, toUserId: req.user.id, readAt: null }, data: { readAt: new Date() } });
    }
    res.json({
      profile: publicProfile(req, other, { revealPhotos: true }),
      ...access,
      messages: messages.map((m) => ({ id: m.id, text: m.text, gift: m.gift, points: m.toUserId === req.user.id ? m.rewardPoints : 0, fromMe: m.fromUserId === req.user.id, createdAt: m.createdAt, read: Boolean(m.readAt) })),
    });
  }),
);

/** POST /api/chats/:userId/unlock — pay coins once to chat with this person. */
router.post(
  '/:userId/unlock',
  asyncHandler(async (req, res) => {
    const other = await otherMember(req);
    const access = await chatAccess(req, other.id);
    if (!access.unlocked) {
      await prisma.$transaction(async (tx) => {
        const paid = await tx.user.updateMany({
          where: { id: req.user.id, coinBalance: { gte: access.price } },
          data: { coinBalance: { decrement: access.price } },
        });
        if (paid.count === 0) throw new HttpError(402, `You need ${access.price} coins to chat. Please buy coins.`);
        await tx.chatUnlock.create({ data: { userId: req.user.id, targetUserId: other.id, coins: access.price } });
      });
    }
    const me = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.json({ unlocked: true, balance: me.coinBalance });
  }),
);

/** POST /api/chats/:userId/messages { text } */
router.post(
  '/:userId/messages',
  asyncHandler(async (req, res) => {
    const { text } = z.object({ text: z.string().trim().min(1, 'Type a message').max(1000) }).parse(req.body);
    const other = await otherMember(req);
    const access = await chatAccess(req, other.id);
    if (!access.unlocked) throw new HttpError(402, `Unlock chat for ${access.price} coins to send messages`);
    const m = await prisma.message.create({ data: { fromUserId: req.user.id, toUserId: other.id, text } });
    res.status(201).json({ id: m.id, text: m.text, fromMe: true, createdAt: m.createdAt, read: false });
  }),
);

/** POST /api/chats/:userId/gift { giftId } — send a gift (costs coins for everyone). */
router.post(
  '/:userId/gift',
  asyncHandler(async (req, res) => {
    const { giftId } = z.object({ giftId: z.string() }).parse(req.body);
    const gift = config.gifts.find((g) => g.id === giftId);
    if (!gift) throw new HttpError(400, 'Unknown gift');
    const other = await otherMember(req);
    const access = await chatAccess(req, other.id);
    if (!access.unlocked) throw new HttpError(402, `Unlock chat for ${access.price} coins first`);
    // Women earn reward points from gifts (half the coins by default)
    const points = other.profile.gender === 'FEMALE' ? Math.floor((gift.coins * config.giftRewardPercent) / 100) : 0;
    const m = await prisma.$transaction(async (tx) => {
      await spendCoins(tx, req.user.id, gift.coins, 'GIFT', `a ${gift.name.toLowerCase()}`);
      if (points > 0) await tx.user.update({ where: { id: other.id }, data: { rewardPoints: { increment: points } } });
      return tx.message.create({
        data: { fromUserId: req.user.id, toUserId: other.id, text: `${gift.emoji} ${gift.name}`, gift: gift.id, rewardPoints: points },
      });
    });
    const me = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.status(201).json({ message: { id: m.id, text: m.text, gift: m.gift, fromMe: true, createdAt: m.createdAt, read: false }, balance: me.coinBalance });
  }),
);

export default router;
