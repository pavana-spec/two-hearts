import { prisma } from './prisma.js';

/**
 * Deletes a member and everything that belongs to them: profile, photos, chats,
 * likes, calls, coins, reward points, reports, blocks and login codes.
 */
export async function deleteAccountCompletely(user) {
  const id = user.id;
  await prisma.$transaction([
    prisma.contactUnlock.deleteMany({ where: { targetUserId: id } }),
    prisma.matchUnlock.deleteMany({ where: { targetUserId: id } }),
    prisma.payment.deleteMany({ where: { targetUserId: id } }),
    prisma.image.deleteMany({ where: { userId: id } }),
    prisma.message.deleteMany({ where: { OR: [{ fromUserId: id }, { toUserId: id }] } }),
    prisma.chatUnlock.deleteMany({ where: { OR: [{ userId: id }, { targetUserId: id }] } }),
    prisma.likeReveal.deleteMany({ where: { OR: [{ userId: id }, { targetUserId: id }] } }),
    prisma.topPicksUnlock.deleteMany({ where: { userId: id } }),
    prisma.coinSpend.deleteMany({ where: { userId: id } }),
    prisma.block.deleteMany({ where: { OR: [{ userId: id }, { blockedId: id }] } }),
    prisma.report.deleteMany({ where: { OR: [{ reporterId: id }, { reportedId: id }] } }),
    prisma.verification.deleteMany({ where: { userId: id } }),
    prisma.payout.deleteMany({ where: { userId: id } }),
    prisma.workEmailCode.deleteMany({ where: { userId: id } }),
    prisma.loginCode.deleteMany({ where: { phone: user.phone } }),
    prisma.user.delete({ where: { id } }), // profile, interests, calls, own payments and unlocks go with it
  ]);
}
