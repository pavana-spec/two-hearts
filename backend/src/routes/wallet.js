import { Router } from 'express';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { createPaymentLink } from '../lib/razorpay.js';
import { callRatesFor } from '../lib/calls.js';

const router = Router();
router.use(requireAuth, requireApprovedProfile);

/** GET /api/wallet — coin balance, coin packs and my call rates. */
router.get(
  '/',
  asyncHandler(async (req, res) => {
    const user = await prisma.user.findUnique({ where: { id: req.user.id }, include: { profile: true } });
    res.json({
      balance: user.coinBalance,
      packs: config.coinPacks,
      rates: callRatesFor(user.profile?.gender),
    });
  }),
);

/** POST /api/wallet/buy { packId } — starts a Razorpay payment for a coin pack. */
router.post(
  '/buy',
  asyncHandler(async (req, res) => {
    const { packId } = z.object({ packId: z.string() }).parse(req.body);
    const pack = config.coinPacks.find((p) => p.id === packId);
    if (!pack) throw new HttpError(400, 'Unknown coin pack');
    const payment = await prisma.payment.create({
      data: {
        userId: req.user.id,
        purpose: 'COINS',
        coins: pack.coins,
        amountPaise: Math.round(pack.priceInr * 100),
        provider: config.paymentsDevMode ? 'DEV' : 'RAZORPAY',
      },
    });
    if (config.paymentsDevMode) {
      return res.status(201).json({ paymentId: payment.id, amount: pack.priceInr, coins: pack.coins, devMode: true });
    }
    const base = config.publicBaseUrl || `${req.protocol}://${req.get('host')}`;
    let link;
    try {
      link = await createPaymentLink({
        amountPaise: payment.amountPaise,
        referenceId: payment.id,
        description: `${pack.coins} coins`,
        phone: req.user.phone,
        callbackUrl: `${base}/api/payments/razorpay/callback`,
      });
    } catch (e) {
      await prisma.payment.update({ where: { id: payment.id }, data: { status: 'FAILED' } });
      console.error(e);
      throw new HttpError(502, 'Payment could not be started, please try again');
    }
    await prisma.payment.update({ where: { id: payment.id }, data: { providerRef: link.id, payUrl: link.short_url } });
    res.status(201).json({ paymentId: payment.id, amount: pack.priceInr, coins: pack.coins, payUrl: link.short_url });
  }),
);

export default router;
