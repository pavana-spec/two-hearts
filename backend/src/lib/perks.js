import { config } from '../config.js';
import { HttpError } from './http.js';

/** "YYYY-MM-DD" in India time; daily limits and bonuses reset at midnight IST. */
export function dayKey(d = new Date()) {
  return new Date(d.getTime() + 5.5 * 3600 * 1000).toISOString().slice(0, 10);
}

/** Start of today (midnight IST) as a Date. */
export function startOfDay(d = new Date()) {
  return new Date(`${dayKey(d)}T00:00:00+05:30`);
}

export const isPremium = (user) => Boolean(user?.premiumUntil && user.premiumUntil.getTime() > Date.now());
export const isMale = (profile) => profile?.gender !== 'FEMALE';

/** Price of a perk for this member: women and (where noted) Premium members get it free. */
export function perkPrice(kind, user, profile) {
  if (!isMale(profile)) return 0;
  const premium = isPremium(user);
  switch (kind) {
    case 'REVEAL':
      return premium ? 0 : config.revealLikePriceMale;
    case 'REWIND':
      return premium ? 0 : config.rewindPriceMale;
    case 'TOP_PICKS':
      return premium ? 0 : config.topPicksPriceMale;
    case 'SUPER_LIKE':
      return config.superLikePriceMale; // Premium's daily free one is handled by the caller
    default:
      return 0;
  }
}

/**
 * Takes coins inside a transaction and records what they were for.
 * Throws 402 when the balance is too low (no partial charge).
 */
export async function spendCoins(tx, userId, coins, kind, what = 'this') {
  if (coins <= 0) return;
  const paid = await tx.user.updateMany({ where: { id: userId, coinBalance: { gte: coins } }, data: { coinBalance: { decrement: coins } } });
  if (paid.count === 0) throw new HttpError(402, `You need ${coins} coins for ${what}. Please buy coins.`);
  await tx.coinSpend.create({ data: { userId, kind, coins } });
}

/** Likes left today for a man without Premium (null = unlimited). */
export async function likesLeft(prisma, user, profile) {
  if (!isMale(profile) || isPremium(user)) return null;
  const used = await prisma.interest.count({ where: { fromUserId: user.id, createdAt: { gte: startOfDay() } } });
  return Math.max(0, config.freeLikesPerDayMale - used);
}

/** Premium members get one free super like a day. */
export async function freeSuperLikeLeft(prisma, user) {
  if (!isPremium(user)) return false;
  const since = startOfDay();
  const [sent, paid] = await Promise.all([
    prisma.interest.count({ where: { fromUserId: user.id, superLike: true, createdAt: { gte: since } } }),
    prisma.coinSpend.count({ where: { userId: user.id, kind: 'SUPER_LIKE', createdAt: { gte: since } } }),
  ]);
  return sent - paid === 0; // no free one used yet today
}
