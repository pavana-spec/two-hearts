import { Router } from 'express';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';
import { requireAuth, requireApprovedProfile } from '../middleware/auth.js';
import { contactPriceFor, fulfilPayment, hasAcceptedInterest } from '../lib/contact.js';
import { createPaymentLink, getPaymentLink, verifyCallbackSignature } from '../lib/razorpay.js';

const router = Router();

const page = (title, text) => `<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title><style>body{font-family:system-ui,sans-serif;background:#FFF8F0;color:#333;display:flex;align-items:center;
justify-content:center;min-height:100vh;margin:0;text-align:center}div{max-width:360px;padding:24px}h1{color:#8E1B3A}</style></head>
<body><div><h1>${title}</h1><p>${text}</p></div></body></html>`;

/**
 * GET /api/payments/razorpay/callback — Razorpay sends the member here after paying.
 * No login: the Razorpay signature proves the payment.
 */
router.get(
  '/razorpay/callback',
  asyncHandler(async (req, res) => {
    const q = req.query;
    const ok =
      q.razorpay_payment_link_status === 'paid' &&
      verifyCallbackSignature({
        linkId: q.razorpay_payment_link_id,
        referenceId: q.razorpay_payment_link_reference_id,
        status: q.razorpay_payment_link_status,
        paymentId: q.razorpay_payment_id,
        signature: q.razorpay_signature,
      });
    if (!ok) {
      return res.status(400).send(page('Payment not completed', 'Please go back to the app and try again.'));
    }
    const payment = await prisma.payment.findUnique({ where: { providerRef: String(q.razorpay_payment_link_id) } });
    if (payment) await fulfilPayment(payment.id, String(q.razorpay_payment_id));
    res.send(page('Payment successful', 'You can close this page and go back to the app.'));
  }),
);

router.use(requireAuth, requireApprovedProfile);

/** GET /api/payments/contact/:targetUserId — price and whether it is already unlocked. */
router.get(
  '/contact/:targetUserId',
  asyncHandler(async (req, res) => {
    const targetUserId = req.params.targetUserId;
    const [unlock, price, accepted] = await Promise.all([
      prisma.contactUnlock.findUnique({ where: { userId_targetUserId: { userId: req.user.id, targetUserId } } }),
      contactPriceFor(req.user.id),
      hasAcceptedInterest(req.user.id, targetUserId),
    ]);
    res.json({ unlocked: Boolean(unlock), price, currency: 'INR', canUnlock: accepted });
  }),
);

/**
 * POST /api/payments/contact/:targetUserId — start unlocking a phone number.
 * Only allowed after an interest between the two was accepted.
 * Returns { unlocked: true } when free, otherwise a payment to complete.
 */
router.post(
  '/contact/:targetUserId',
  asyncHandler(async (req, res) => {
    const targetUserId = req.params.targetUserId;
    const target = await prisma.user.findUnique({ where: { id: targetUserId }, include: { profile: true } });
    if (!target?.profile || target.status !== 'APPROVED' || target.role !== 'USER') {
      throw new HttpError(404, 'Profile not found');
    }
    if (!(await hasAcceptedInterest(req.user.id, targetUserId))) {
      throw new HttpError(403, 'You can view the phone number once your interest is accepted');
    }
    const existing = await prisma.contactUnlock.findUnique({
      where: { userId_targetUserId: { userId: req.user.id, targetUserId } },
    });
    if (existing) return res.json({ unlocked: true });

    const price = await contactPriceFor(req.user.id);
    if (price <= 0) {
      await prisma.contactUnlock.create({ data: { userId: req.user.id, targetUserId } });
      return res.json({ unlocked: true });
    }

    const payment = await prisma.payment.create({
      data: {
        userId: req.user.id,
        targetUserId,
        amountPaise: Math.round(price * 100),
        provider: config.paymentsDevMode ? 'DEV' : 'RAZORPAY',
      },
    });
    if (config.paymentsDevMode) {
      return res.status(201).json({ unlocked: false, paymentId: payment.id, amount: price, devMode: true });
    }
    const base = config.publicBaseUrl || `${req.protocol}://${req.get('host')}`;
    let link;
    try {
      link = await createPaymentLink({
        amountPaise: payment.amountPaise,
        referenceId: payment.id,
        description: `Phone number of ${target.profile.fullName}`,
        phone: req.user.phone,
        callbackUrl: `${base}/api/payments/razorpay/callback`,
      });
    } catch (e) {
      await prisma.payment.update({ where: { id: payment.id }, data: { status: 'FAILED' } });
      console.error(e);
      throw new HttpError(502, 'Payment could not be started, please try again');
    }
    await prisma.payment.update({ where: { id: payment.id }, data: { providerRef: link.id, payUrl: link.short_url } });
    res.status(201).json({ unlocked: false, paymentId: payment.id, amount: price, payUrl: link.short_url });
  }),
);

/** GET /api/payments/:id — payment status; checks Razorpay if still waiting. */
router.get(
  '/:id',
  asyncHandler(async (req, res) => {
    let payment = await prisma.payment.findUnique({ where: { id: req.params.id } });
    if (!payment || payment.userId !== req.user.id) throw new HttpError(404, 'Payment not found');
    if (payment.status === 'CREATED' && payment.provider === 'RAZORPAY' && payment.providerRef) {
      try {
        const link = await getPaymentLink(payment.providerRef);
        if (link.status === 'paid') {
          const paymentId = link.payments?.find((p) => p.status === 'captured')?.payment_id;
          await fulfilPayment(payment.id, paymentId);
        } else if (['expired', 'cancelled'].includes(link.status)) {
          await prisma.payment.update({ where: { id: payment.id }, data: { status: 'EXPIRED' } });
        }
        payment = await prisma.payment.findUnique({ where: { id: payment.id } });
      } catch (e) {
        console.error(e);
      }
    }
    res.json({ id: payment.id, status: payment.status, unlocked: payment.status === 'PAID' });
  }),
);

/** POST /api/payments/:id/dev-complete — test mode only: pretend the payment succeeded. */
router.post(
  '/:id/dev-complete',
  asyncHandler(async (req, res) => {
    if (!config.paymentsDevMode) throw new HttpError(404, 'Not found');
    const payment = await prisma.payment.findUnique({ where: { id: req.params.id } });
    if (!payment || payment.userId !== req.user.id) throw new HttpError(404, 'Payment not found');
    await fulfilPayment(payment.id, `dev_${Date.now()}`);
    res.json({ id: payment.id, status: 'PAID', unlocked: true });
  }),
);

export default router;
