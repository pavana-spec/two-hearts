import { config } from '../config.js';
import { prisma } from './prisma.js';

/** Price in rupees for this viewer to see one phone number. */
export async function contactPriceFor(userId) {
  const profile = await prisma.profile.findUnique({ where: { userId } });
  return profile?.gender === 'FEMALE' ? config.contactPriceFemale : config.contactPriceMale;
}

/** User ids whose phone numbers this viewer has unlocked. */
export async function unlockedSet(userId, targetIds) {
  if (!targetIds.length) return new Set();
  const rows = await prisma.contactUnlock.findMany({ where: { userId, targetUserId: { in: targetIds } } });
  return new Set(rows.map((r) => r.targetUserId));
}

/** An accepted interest in either direction: both sides agreed to connect. */
export async function hasAcceptedInterest(a, b) {
  const row = await prisma.interest.findFirst({
    where: {
      status: 'ACCEPTED',
      OR: [
        { fromUserId: a, toUserId: b },
        { fromUserId: b, toUserId: a },
      ],
    },
  });
  return Boolean(row);
}

/**
 * Marks a payment paid and gives the member what they bought: a phone-number
 * unlock or coins. Safe to call more than once (coins are only added once).
 */
export async function fulfilPayment(paymentId, providerPaymentId) {
  return prisma.$transaction(async (tx) => {
    const payment = await tx.payment.findUnique({ where: { id: paymentId } });
    if (!payment) return null;
    const flipped = await tx.payment.updateMany({
      where: { id: payment.id, status: { not: 'PAID' } },
      data: { status: 'PAID', providerPaymentId: providerPaymentId ?? payment.providerPaymentId },
    });
    if (payment.purpose === 'COINS') {
      if (flipped.count === 1) {
        // First coin pack ever: bonus coins (double by default)
        const earlier = await tx.payment.count({
          where: { userId: payment.userId, purpose: 'COINS', status: 'PAID', id: { not: payment.id } },
        });
        const bonus = earlier === 0 ? Math.floor((payment.coins * config.firstPurchaseBonusPercent) / 100) : 0;
        await tx.user.update({ where: { id: payment.userId }, data: { coinBalance: { increment: payment.coins + bonus } } });
      }
    } else {
      await tx.contactUnlock.upsert({
        where: { userId_targetUserId: { userId: payment.userId, targetUserId: payment.targetUserId } },
        create: { userId: payment.userId, targetUserId: payment.targetUserId, paymentId: payment.id },
        update: {},
      });
    }
    return payment;
  });
}
