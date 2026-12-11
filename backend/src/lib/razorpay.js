import crypto from 'node:crypto';
import { config } from '../config.js';

const API = 'https://api.razorpay.com/v1';

function authHeader() {
  if (!config.razorpayKeyId || !config.razorpayKeySecret) {
    throw new Error('Razorpay keys are not set (RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET)');
  }
  return 'Basic ' + Buffer.from(`${config.razorpayKeyId}:${config.razorpayKeySecret}`).toString('base64');
}

async function call(method, path, body) {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: { Authorization: authHeader(), 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json();
  if (!res.ok) throw new Error(json?.error?.description || `Razorpay error ${res.status}`);
  return json;
}

/** Creates a Razorpay Payment Link; the member pays on Razorpay's own page (UPI, cards, wallets). */
export function createPaymentLink({ amountPaise, referenceId, description, phone, callbackUrl }) {
  return call('POST', '/payment_links', {
    amount: amountPaise,
    currency: 'INR',
    reference_id: referenceId,
    description,
    customer: { contact: phone },
    notify: { sms: false, email: false },
    reminder_enable: false,
    expire_by: Math.floor(Date.now() / 1000) + 60 * 60, // 1 hour
    callback_url: callbackUrl,
    callback_method: 'get',
  });
}

export const getPaymentLink = (id) => call('GET', `/payment_links/${id}`);

/** Checks the signature Razorpay adds when it redirects back after payment. */
export function verifyCallbackSignature({ linkId, referenceId, status, paymentId, signature }) {
  const payload = `${linkId}|${referenceId}|${status}|${paymentId}`;
  const expected = crypto.createHmac('sha256', config.razorpayKeySecret).update(payload).digest('hex');
  const a = Buffer.from(expected);
  const b = Buffer.from(String(signature || ''));
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}
