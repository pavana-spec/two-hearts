import { config } from '../config.js';

export const emailConfigured = () => Boolean(config.brevoApiKey && config.emailFrom);

/**
 * Sends the login code with Brevo's HTTPS email API.
 * (Render's free plan blocks SMTP ports, so plain SMTP can't be used.)
 */
export async function sendLoginCodeEmail(to, code) {
  return sendCodeEmail(to, code, {
    subject: `${code} is your Two Hearts login code`,
    intro: 'Your <b>Two Hearts</b> login code is:',
    text: `Your Two Hearts login code is ${code}.`,
    footer: "If you didn't try to log in, you can ignore this email.",
  });
}

/** Confirms a member's company email. */
export async function sendWorkEmailCode(to, code) {
  return sendCodeEmail(to, code, {
    subject: `${code} confirms your work email on Two Hearts`,
    intro: 'Use this code in <b>Two Hearts</b> to confirm this is your work email:',
    text: `Your Two Hearts work email code is ${code}.`,
    footer: "If you didn't ask for this, you can ignore this email.",
  });
}

async function sendCodeEmail(to, code, { subject, intro, text, footer }) {
  const res = await fetch('https://api.brevo.com/v3/smtp/email', {
    method: 'POST',
    headers: { 'api-key': config.brevoApiKey, 'content-type': 'application/json', accept: 'application/json' },
    body: JSON.stringify({
      sender: { email: config.emailFrom, name: config.emailFromName },
      to: [{ email: to }],
      subject,
      textContent: `${text} It is valid for 10 minutes. Do not share it with anyone.`,
      htmlContent: `<div style="font-family:Arial,sans-serif;font-size:15px;color:#333">
        <p>${intro}</p>
        <p style="font-size:30px;letter-spacing:6px;font-weight:bold;color:#c2185b">${code}</p>
        <p>It is valid for 10 minutes. Do not share it with anyone.</p>
        <p style="color:#888;font-size:12px">${footer}</p></div>`,
    }),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => '');
    throw new Error(`Brevo error ${res.status}: ${text.slice(0, 200)}`);
  }
}
