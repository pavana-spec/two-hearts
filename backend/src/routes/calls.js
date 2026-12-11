import { isBlocked } from '../lib/safety.js';
import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { hasAcceptedInterest } from '../lib/contact.js';
import { publicProfile } from '../lib/serialize.js';
import {
  ACTIVE_STATUSES,
  agoraTokenFor,
  callRatesFor,
  chargeForCall,
  expireStaleCalls,
  settleCall,
} from '../lib/calls.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

const CALLER_UID = 1;
const CALLEE_UID = 2;

async function payload(req, call, { withToken = false } = {}) {
  const isCaller = call.callerId === req.user.id;
  const otherId = isCaller ? call.calleeId : call.callerId;
  const other = await prisma.user.findUnique({ where: { id: otherId }, include: { profile: true } });
  const uid = isCaller ? CALLER_UID : CALLEE_UID;
  return {
    id: call.id,
    type: call.type,
    status: call.status,
    role: isCaller ? 'caller' : 'callee',
    ratePerMin: call.ratePerMin,
    price: call.price, // flat coins for this call (unlimited time)
    maxSeconds: call.maxSeconds,
    startedAt: call.startedAt,
    endedAt: call.endedAt,
    durationSeconds: call.durationSeconds,
    coinsCharged: isCaller ? call.coinsCharged : undefined,
    devMode: config.callsDevMode || !config.agoraAppId,
    agora: withToken
      ? { appId: config.agoraAppId || null, channel: call.channelName, uid, token: agoraTokenFor(call, uid) }
      : undefined,
    other: other?.profile ? publicProfile(req, other) : null,
  };
}

async function loadOwnCall(req) {
  const call = await prisma.call.findUnique({ where: { id: req.params.id } });
  if (!call || (call.callerId !== req.user.id && call.calleeId !== req.user.id)) {
    throw new HttpError(404, 'Call not found');
  }
  return call;
}

/**
 * POST /api/calls { calleeId, type: VOICE|VIDEO }
 * Starts ringing. Only between members whose interest was accepted. The caller
 * must have coins for at least one minute (unless calls are free for them).
 */
router.post(
  '/',
  asyncHandler(async (req, res) => {
    const { calleeId, type } = z
      .object({ calleeId: z.string().min(1), type: z.enum(['VOICE', 'VIDEO']) })
      .parse(req.body);
    if (calleeId === req.user.id) throw new HttpError(400, 'You cannot call yourself');
    const [me, callee] = await Promise.all([
      prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } }),
      prisma.user.findUnique({ where: { id: calleeId }, include: { profile: true } }),
    ]);
    if (!callee?.profile || callee.status !== 'APPROVED' || callee.role !== 'USER') {
      throw new HttpError(404, 'Profile not found');
    }
    if (await isBlocked(me.id, callee.id)) throw new HttpError(404, 'Profile not found');
    if (!(await hasAcceptedInterest(me.id, callee.id))) {
      throw new HttpError(403, 'You can call once your interest is accepted');
    }
    await expireStaleCalls([me.id, callee.id]);
    const busy = await prisma.call.findFirst({
      where: {
        status: { in: ACTIVE_STATUSES },
        OR: [{ callerId: { in: [me.id, callee.id] } }, { calleeId: { in: [me.id, callee.id] } }],
      },
    });
    if (busy) {
      throw new HttpError(409, busy.callerId === me.id || busy.calleeId === me.id ? 'You are already on a call' : 'They are on another call. Try again later.');
    }
    // One flat price per call, talk as long as you like. Charged only when answered.
    const price = callRatesFor(me.profile.gender)[type];
    if (price > 0 && me.coinBalance < price) {
      throw new HttpError(402, `You need ${price} coins for a ${type.toLowerCase()} call. Please recharge.`);
    }
    const call = await prisma.call.create({
      data: {
        callerId: me.id,
        calleeId: callee.id,
        type,
        ratePerMin: 0,
        price,
        maxSeconds: config.callMaxSeconds,
        channelName: `call_${me.id}_${Date.now()}`,
      },
    });
    res.status(201).json(await payload(req, call, { withToken: true }));
  }),
);

/** GET /api/calls/incoming — a call ringing for me right now (the app checks this every few seconds). */
router.get(
  '/incoming',
  asyncHandler(async (req, res) => {
    await expireStaleCalls([req.user.id]);
    const call = await prisma.call.findFirst({
      where: { calleeId: req.user.id, status: 'RINGING' },
      orderBy: { createdAt: 'desc' },
    });
    res.json(call ? await payload(req, call) : null);
  }),
);

/** GET /api/calls/history — my recent calls. */
router.get(
  '/history',
  asyncHandler(async (req, res) => {
    const calls = await prisma.call.findMany({
      where: { OR: [{ callerId: req.user.id }, { calleeId: req.user.id }] },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    res.json(await Promise.all(calls.map((c) => payload(req, c))));
  }),
);

/** GET /api/calls/:id — current status (the caller checks this while it rings). */
router.get(
  '/:id',
  asyncHandler(async (req, res) => {
    let call = await loadOwnCall(req);
    await expireStaleCalls([call.callerId]);
    call = await prisma.call.findUnique({ where: { id: call.id } });
    res.json(await payload(req, call));
  }),
);

/** POST /api/calls/:id/accept — the person being called answers. */
router.post(
  '/:id/accept',
  asyncHandler(async (req, res) => {
    const call = await loadOwnCall(req);
    if (call.calleeId !== req.user.id) throw new HttpError(403, 'Only the person being called can answer');
    await expireStaleCalls([call.calleeId]);
    // Answering takes the caller's flat price, once
    const result = await prisma.$transaction(async (tx) => {
      const updated = await tx.call.updateMany({
        where: { id: call.id, status: 'RINGING' },
        data: { status: 'ACTIVE', startedAt: new Date(), coinsCharged: call.price },
      });
      if (updated.count !== 1) return 'ENDED';
      if (!(await chargeForCall(tx, call))) {
        await tx.call.update({ where: { id: call.id }, data: { status: 'CANCELLED', endedAt: new Date(), coinsCharged: 0 } });
        return 'NO_COINS';
      }
      return 'OK';
    });
    if (result === 'ENDED') throw new HttpError(410, 'This call has ended');
    if (result === 'NO_COINS') throw new HttpError(410, 'The caller no longer has enough coins, so the call was cancelled');
    res.json(await payload(req, await prisma.call.findUnique({ where: { id: call.id } }), { withToken: true }));
  }),
);

/** POST /api/calls/:id/decline — the person being called says no. */
router.post(
  '/:id/decline',
  asyncHandler(async (req, res) => {
    const call = await loadOwnCall(req);
    if (call.calleeId !== req.user.id) throw new HttpError(403, 'Only the person being called can decline');
    await prisma.call.updateMany({
      where: { id: call.id, status: 'RINGING' },
      data: { status: 'DECLINED', endedAt: new Date() },
    });
    res.json(await payload(req, await prisma.call.findUnique({ where: { id: call.id } })));
  }),
);

/** POST /api/calls/:id/end — hang up (either side). Nothing more is charged: the price was taken on answer. */
router.post(
  '/:id/end',
  asyncHandler(async (req, res) => {
    const call = await loadOwnCall(req);
    if (call.status === 'RINGING') {
      await prisma.call.updateMany({
        where: { id: call.id, status: 'RINGING' },
        data: { status: call.callerId === req.user.id ? 'CANCELLED' : 'DECLINED', endedAt: new Date() },
      });
    } else if (call.status === 'ACTIVE') {
      await settleCall(call.id);
    }
    const final = await prisma.call.findUnique({ where: { id: call.id } });
    const me = await prisma.user.findUnique({ where: { id: req.user.id } });
    res.json({ ...(await payload(req, final)), balance: me.coinBalance });
  }),
);

export default router;
