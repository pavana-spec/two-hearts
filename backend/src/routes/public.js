import express, { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { asyncHandler } from '../lib/http.js';

/** Public web pages (no login): the account-deletion page Google Play asks for. */
const router = Router();
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

const page = (title, body) => `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(title)} · Two Hearts</title>
<style>
body{margin:0;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#fff5f7;color:#2a1a20;line-height:1.55}
main{max-width:620px;margin:0 auto;padding:32px 20px 60px}
h1{color:#d6305f;font-size:28px;margin:0 0 4px}.brand{color:#d6305f;font-weight:700;letter-spacing:.3px}
.card{background:#fff;border-radius:18px;padding:22px;box-shadow:0 8px 24px rgba(214,48,95,.1);margin-top:18px}
label{display:block;font-weight:600;margin:14px 0 6px}
input,textarea{width:100%;box-sizing:border-box;padding:12px;border:1px solid #e3b8c5;border-radius:12px;font:inherit}
button{margin-top:18px;background:#d6305f;color:#fff;border:0;border-radius:24px;padding:13px 22px;font:inherit;font-weight:700;cursor:pointer}
ol li,ul li{margin:6px 0}.muted{color:#7a6670;font-size:14px}
</style></head><body><main><div class="brand">♥ Two Hearts</div>${body}</main></body></html>`;

/** GET /delete-account */
router.get('/delete-account', (_req, res) => {
  res.send(
    page(
      'Delete your account',
      `<h1>Delete your Two Hearts account</h1>
<p>You can delete your account and all its data at any time.</p>
<div class="card"><h3 style="margin-top:0">Fastest: from the app</h3>
<ol><li>Open Two Hearts and go to <b>My profile</b>.</li><li>Tap <b>Delete my account</b> at the bottom.</li>
<li>Type <b>DELETE</b> to confirm. Your account is deleted right away.</li></ol></div>
<div class="card"><h3 style="margin-top:0">No longer have the app? Ask us here</h3>
<form method="post" action="/delete-account">
<label for="phone">Mobile number used on Two Hearts</label><input id="phone" name="phone" inputmode="tel" required placeholder="98765 43210" maxlength="20">
<label for="email">Email on your account (helps us confirm it's you)</label><input id="email" name="email" type="email" maxlength="120" placeholder="you@example.com">
<label for="reason">Anything you'd like to tell us? (optional)</label><textarea id="reason" name="reason" rows="3" maxlength="500"></textarea>
<button type="submit">Request deletion</button></form>
<p class="muted">We delete the account within 7 days and may contact you on the email above to confirm.</p></div>
<div class="card"><h3 style="margin-top:0">What gets deleted</h3>
<ul><li>Your profile, photos and selfie verification</li><li>Your chats, likes, matches, gifts and call history</li>
<li>Your coin balance and reward points (these cannot be refunded or recovered)</li><li>Your login details</li></ul>
<p class="muted">Payment records may be kept for up to 8 years where Indian tax law requires it. They are not linked to a profile.</p></div>`,
    ),
  );
});

const limiter = rateLimit({ windowMs: 60 * 60 * 1000, limit: 10, standardHeaders: true, legacyHeaders: false });

/** POST /delete-account (form) */
router.post(
  '/delete-account',
  limiter,
  express.urlencoded({ extended: false, limit: '10kb' }),
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        phone: z.string().trim().min(10).max(20),
        email: z.string().trim().toLowerCase().max(120).optional().or(z.literal('')),
        reason: z.string().trim().max(500).optional(),
      })
      .safeParse(req.body);
    const digits = parsed.success ? parsed.data.phone.replace(/[^\d+]/g, '') : '';
    const phone = /^\d{10}$/.test(digits) ? `+91${digits}` : digits.startsWith('+') ? digits : `+${digits}`;
    if (!parsed.success || !/^\+\d{10,15}$/.test(phone)) {
      return res.status(400).send(page('Check your number', `<h1>Please check your number</h1><p>Enter the 10-digit mobile number you use on Two Hearts.</p><p><a href="/delete-account">Go back</a></p>`));
    }
    await prisma.deletionRequest.create({ data: { phone, email: parsed.data.email || null, reason: parsed.data.reason || null } });
    res.send(page('Request received', `<h1>Request received</h1><div class="card"><p>We'll delete the Two Hearts account for <b>${esc(phone)}</b> within 7 days.</p><p class="muted">If you still have the app, you can also delete it yourself right now from <b>My profile → Delete my account</b>.</p></div>`));
  }),
);

export default router;
