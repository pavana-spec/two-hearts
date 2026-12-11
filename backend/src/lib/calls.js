import agoraToken from 'agora-token';
import { config } from '../config.js';
import { prisma } from './prisma.js';

const { RtcTokenBuilder, RtcRole } = agoraToken;

export const ACTIVE_STATUSES = ['RINGING', 'ACTIVE'];

/** Flat coins per call this member pays when they call, by their gender. */
export function callRatesFor(gender) {
  return config.callRates[gender] || config.callRates.MALE;
}

/** Agora token for one side of the call. It lasts as long as the call's safety limit. */
export function agoraTokenFor(call, uid) {
  if (config.callsDevMode || !config.agoraAppId) return null;
  if (!config.agoraAppCertificate) throw new Error('AGORA_APP_CERTIFICATE is not set');
  const seconds = call.maxSeconds + config.ringTimeoutSeconds + 60;
  return RtcTokenBuilder.buildTokenWithUid(
    config.agoraAppId,
    config.agoraAppCertificate,
    call.channelName,
    uid,
    RtcRole.PUBLISHER,
    seconds,
    seconds,
  );
}

/**
 * Ends an active call. The flat price was already taken when the call was
 * answered, so nothing more is charged here, however long the call lasted.
 */
export async function settleCall(callId, now = new Date()) {
  return prisma.$transaction(async (tx) => {
    const call = await tx.call.findUnique({ where: { id: callId } });
    if (!call || call.status !== 'ACTIVE') return call;
    const elapsed = Math.max(0, Math.floor((now - call.startedAt) / 1000));
    const seconds = Math.min(elapsed, call.maxSeconds);
    await tx.call.updateMany({
      where: { id: call.id, status: 'ACTIVE' },
      data: { status: 'ENDED', endedAt: now, durationSeconds: seconds },
    });
    return tx.call.findUnique({ where: { id: call.id } });
  });
}

/** Takes the call's flat price from the caller when it is answered. False if they no longer have the coins. */
export async function chargeForCall(tx, call) {
  if (call.price <= 0) return true;
  const paid = await tx.user.updateMany({
    where: { id: call.callerId, coinBalance: { gte: call.price } },
    data: { coinBalance: { decrement: call.price } },
  });
  return paid.count === 1;
}

/**
 * Tidies calls that were left open: unanswered rings become MISSED, and calls
 * that ran past their time (e.g. the app was closed) are ended and charged.
 */
export async function expireStaleCalls(userIds, now = new Date()) {
  const ringCutoff = new Date(now - config.ringTimeoutSeconds * 1000);
  await prisma.call.updateMany({
    where: {
      status: 'RINGING',
      createdAt: { lt: ringCutoff },
      OR: [{ callerId: { in: userIds } }, { calleeId: { in: userIds } }],
    },
    data: { status: 'MISSED', endedAt: now },
  });
  const active = await prisma.call.findMany({
    where: { status: 'ACTIVE', OR: [{ callerId: { in: userIds } }, { calleeId: { in: userIds } }] },
  });
  for (const c of active) {
    if (now - c.startedAt > (c.maxSeconds + 30) * 1000) await settleCall(c.id, now);
  }
}
