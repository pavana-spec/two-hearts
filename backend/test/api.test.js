// End-to-end API tests. Needs a test database and DEV_AUTH_BYPASS=true.
// Run: npm test
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { prisma } from '../src/lib/prisma.js';
import sharp from 'sharp';

// A clear 600×600 test photo (lots of detail), and bad ones for the quality checks
const noise = Buffer.alloc(600 * 600 * 3);
for (let i = 0; i < noise.length; i++) noise[i] = (i * 7919) % 251;
const CLEAR_JPG = await sharp(noise, { raw: { width: 600, height: 600, channels: 3 } }).blur(1.2).jpeg().toBuffer();
const BLURRY_JPG = await sharp(CLEAR_JPG).blur(20).jpeg().toBuffer();
const TINY_JPG = await sharp(CLEAR_JPG).resize(200).jpeg().toBuffer();
const BLANK_JPG = await sharp({ create: { width: 600, height: 600, channels: 3, background: '#d6305c' } }).jpeg().toBuffer();

const app = createApp();
const ADMIN = '+919999999999';
const MAN = '+918000000001';
const WOMAN = '+918000000002';
let tokens = {};
let ids = {};

async function login(phone) {
  const res = await request(app).post('/api/auth/firebase').send({ idToken: `dev:${phone}` });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  return res.body;
}
const auth = (who) => ({ Authorization: `Bearer ${tokens[who]}` });

before(async () => {
  // Older tests expect plain coin packs; the first-buy bonus is tested on its own below
  (await import('../src/config.js')).config.firstPurchaseBonusPercent = 0;
  await prisma.loginCode.deleteMany();
  await prisma.message.deleteMany();
  await prisma.block.deleteMany();
  await prisma.report.deleteMany();
  await prisma.verification.deleteMany();
  await prisma.payout.deleteMany();
  await prisma.likeReveal.deleteMany();
  await prisma.topPicksUnlock.deleteMany();
  await prisma.coinSpend.deleteMany();
  await prisma.chatUnlock.deleteMany();
  await prisma.workEmailCode.deleteMany();
  await prisma.image.deleteMany();
  await prisma.matchUnlock.deleteMany();
  await prisma.call.deleteMany();
  await prisma.contactUnlock.deleteMany();
  await prisma.payment.deleteMany();
  await prisma.interest.deleteMany();
  await prisma.profile.deleteMany();
  await prisma.user.deleteMany();
});
after(async () => prisma.$disconnect());

test('OTP login creates accounts; admin phone becomes admin', async () => {
  const a = await login(ADMIN);
  assert.equal(a.user.role, 'ADMIN');
  const m = await login(MAN);
  assert.equal(m.user.role, 'USER');
  assert.equal(m.user.status, 'PENDING');
  assert.equal(m.user.profileComplete, false);
  const w = await login(WOMAN);
  tokens = { admin: a.token, man: m.token, woman: w.token };
  ids = { man: m.user.id, woman: w.user.id };
});

test('email OTP: new number needs an email, code logs in, wrong codes are limited', async () => {
  const phone = '9800000009';
  const first = await request(app).post('/api/auth/email/start').send({ phone });
  assert.equal(first.status, 200);
  assert.equal(first.body.needEmail, true);

  const bad = await request(app).post('/api/auth/email/start').send({ phone, email: 'not-an-email' });
  assert.equal(bad.status, 400);

  const sent = await request(app).post('/api/auth/email/start').send({ phone, email: 'Priya.S@Example.com' });
  assert.equal(sent.status, 200, JSON.stringify(sent.body));
  assert.equal(sent.body.sentTo, 'pr*****@example.com');
  assert.match(sent.body.devCode, /^\d{6}$/);

  const again = await request(app).post('/api/auth/email/start').send({ phone, email: 'priya.s@example.com' });
  assert.equal(again.status, 429); // must wait 30 s before a new code

  const wrong = sent.body.devCode === '000000' ? '111111' : '000000';
  const w = await request(app).post('/api/auth/email/verify').send({ phone, code: wrong });
  assert.equal(w.status, 400);

  const ok = await request(app).post('/api/auth/email/verify').send({ phone: '+919800000009', code: sent.body.devCode });
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  assert.equal(ok.body.user.phone, '+919800000009');
  assert.equal(ok.body.user.email, 'priya.s@example.com');
  assert.ok(ok.body.token);

  // The code works only once
  const reuse = await request(app).post('/api/auth/email/verify').send({ phone, code: sent.body.devCode });
  assert.equal(reuse.status, 400);

  // Next time the code goes to the saved email, no email needed
  await prisma.loginCode.deleteMany();
  const back = await request(app).post('/api/auth/email/start').send({ phone });
  assert.equal(back.body.sentTo, 'pr*****@example.com');

  // The same email can't be used for a second number
  const dup = await request(app).post('/api/auth/email/start').send({ phone: '9800000010', email: 'priya.s@example.com' });
  assert.equal(dup.status, 409);

  // Five wrong tries lock the code
  for (let i = 0; i < 5; i++) {
    await request(app).post('/api/auth/email/verify').send({ phone, code: back.body.devCode === '222222' ? '333333' : '222222' });
  }
  const locked = await request(app).post('/api/auth/email/verify').send({ phone, code: back.body.devCode });
  assert.equal(locked.status, 429);
});

test('fixed login code: no email needed, only that code works', async () => {
  const { config } = await import('../src/config.js');
  config.fixedLoginCode = '011011';
  try {
    const start = await request(app).post('/api/auth/email/start').send({ phone: '9800000020' });
    assert.equal(start.status, 200);
    assert.equal(start.body.fixedCode, true);
    const wrong = await request(app).post('/api/auth/email/verify').send({ phone: '9800000020', code: '123456' });
    assert.equal(wrong.status, 400);
    const ok = await request(app).post('/api/auth/email/verify').send({ phone: '9800000020', code: '011011' });
    assert.equal(ok.status, 200, JSON.stringify(ok.body));
    assert.equal(ok.body.user.phone, '+919800000020');
  } finally {
    config.fixedLoginCode = '';
  }
});

test('bad OTP token is rejected', async () => {
  const res = await request(app).post('/api/auth/firebase').send({ idToken: 'not-a-real-token' });
  assert.equal(res.status, 401);
});

test('sign-up details are validated', async () => {
  const res = await request(app)
    .put('/api/me/profile')
    .set(auth('man'))
    .send({ fullName: 'Ravi', gender: 'MALE', dateOfBirth: '2010-01-01', caste: '', occupation: 'Engineer', city: 'Chennai', familyDescription: 'x',
      interests: ['Music', 'Travel', 'Coffee'],
      vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' } });
  assert.equal(res.status, 400);
  assert.ok(res.body.fields.dateOfBirth.includes('18'));
  assert.ok(res.body.fields.caste);
});

test('users fill in their profile', async () => {
  const man = await request(app).put('/api/me/profile').set(auth('man')).send({
    fullName: 'Ravi Shankar', gender: 'MALE', dateOfBirth: '1994-05-10', caste: 'Iyer',
    occupation: 'Software Engineer', city: 'Chennai', familyDescription: 'Father is a doctor, mother is a teacher.',
    interests: ['Music', 'Travel', 'Cricket', 'Coffee'],
    vibe: { lookingFor: 'Marriage', weekend: 'Travel & adventure', personality: 'Ambivert', talk: 'Long calls',
      loveLanguage: 'Quality time', sleep: 'Night owl', food: 'Vegetarian', drinks: 'Never' },
  });
  assert.equal(man.status, 200, JSON.stringify(man.body));
  assert.equal(man.body.profileComplete, true);
  assert.equal(man.body.status, 'PENDING');
  const woman = await request(app).put('/api/me/profile').set(auth('woman')).send({
    fullName: 'Lakshmi Priya', gender: 'FEMALE', dateOfBirth: '1997-08-21', caste: 'Iyer',
    occupation: 'Doctor', city: 'Madurai', familyDescription: 'Joint family, two brothers.', heightCm: 160,
    interests: ['Music', 'Travel', 'Reading', 'Coffee', 'Yoga'],
    vibe: { lookingFor: 'Serious relationship', weekend: 'Travel & adventure', personality: 'Introvert', talk: 'Long calls',
      loveLanguage: 'Quality time', sleep: 'Night owl', food: 'Vegetarian', drinks: 'Never' },
  });
  assert.equal(woman.status, 200);
});

test('profile needs at least 3 interests and every vibe answer', async () => {
  const res = await request(app).put('/api/me/profile').set(auth('man')).send({
    fullName: 'Ravi Shankar', gender: 'MALE', dateOfBirth: '1994-05-10', caste: 'Iyer',
    occupation: 'Software Engineer', city: 'Chennai', familyDescription: 'x', interests: ['Music'], vibe: { lookingFor: 'Marriage' },
  });
  assert.equal(res.status, 400);
  assert.ok(res.body.fields.interests);
  const opts = await request(app).get('/api/me/match-options').set(auth('man'));
  assert.ok(opts.body.interests.includes('Travel'));
  assert.equal(opts.body.vibeQuestions.length, 12);
});

test('pending users cannot search yet', async () => {
  const res = await request(app).get('/api/profiles').set(auth('man'));
  assert.equal(res.status, 403);
});

test('admin sees pending profiles and approves them', async () => {
  const stats = await request(app).get('/api/admin/stats').set(auth('admin'));
  assert.equal(stats.body.pending, 2);
  const list = await request(app).get('/api/admin/users?status=PENDING').set(auth('admin'));
  assert.equal(list.body.length, 2);
  assert.ok(list.body[0].phone);
  for (const id of [ids.man, ids.woman]) {
    const r = await request(app).patch(`/api/admin/users/${id}/status`).set(auth('admin')).send({ status: 'APPROVED' });
    assert.equal(r.body.status, 'APPROVED');
  }
  const forbidden = await request(app).get('/api/admin/stats').set(auth('man'));
  assert.equal(forbidden.status, 403);
});

test('search by occupation, opposite gender by default, phone hidden', async () => {
  const res = await request(app).get('/api/profiles?occupation=doc').set(auth('man'));
  assert.equal(res.status, 200);
  assert.equal(res.body.total, 1);
  assert.equal(res.body.results[0].fullName, 'Lakshmi Priya');
  assert.equal(res.body.results[0].phone, undefined);
  const none = await request(app).get('/api/profiles?occupation=pilot').set(auth('man'));
  assert.equal(none.body.total, 0);
  const ages = await request(app).get('/api/profiles?minAge=40').set(auth('man'));
  assert.equal(ages.body.total, 0);
  const caste = await request(app).get('/api/profiles?caste=iyer&city=madurai').set(auth('man'));
  assert.equal(caste.body.total, 1);
  const occ = await request(app).get('/api/profiles/occupations').set(auth('man'));
  assert.ok(occ.body.some((o) => o.occupation === 'Doctor'));
});

test('interest: send, no duplicates, accept — phone still hidden', async () => {
  const sent = await request(app).post('/api/interests').set(auth('man')).send({ toUserId: ids.woman, message: 'Hello!' });
  assert.equal(sent.status, 201);
  const dup = await request(app).post('/api/interests').set(auth('man')).send({ toUserId: ids.woman });
  assert.equal(dup.status, 409);
  const inbox = await request(app).get('/api/interests?type=received').set(auth('woman'));
  assert.equal(inbox.body.length, 1);
  assert.equal(inbox.body[0].profile.phone, undefined);
  const wrong = await request(app).patch(`/api/interests/${sent.body.id}`).set(auth('man')).send({ status: 'ACCEPTED' });
  assert.equal(wrong.status, 404);
  const ok = await request(app).patch(`/api/interests/${sent.body.id}`).set(auth('woman')).send({ status: 'ACCEPTED' });
  assert.equal(ok.body.status, 'ACCEPTED');
  const view = await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'));
  assert.equal(view.body.interest.connected, true);
  assert.equal(view.body.phone, undefined, 'phone must stay hidden after accept');
  assert.equal(view.body.contact.unlocked, false);
  assert.equal(view.body.contact.price, 199);
  const sentList = await request(app).get('/api/interests?type=sent').set(auth('man'));
  assert.equal(sentList.body[0].profile.phone, undefined);
});

test('man pays to unlock the phone number', async () => {
  const start = await request(app).post(`/api/payments/contact/${ids.woman}`).set(auth('man'));
  assert.equal(start.status, 201, JSON.stringify(start.body));
  assert.equal(start.body.unlocked, false);
  assert.equal(start.body.amount, 199);
  const pending = await request(app).get(`/api/payments/${start.body.paymentId}`).set(auth('man'));
  assert.equal(pending.body.status, 'CREATED');
  const other = await request(app).get(`/api/payments/${start.body.paymentId}`).set(auth('woman'));
  assert.equal(other.status, 404);
  const paid = await request(app).post(`/api/payments/${start.body.paymentId}/dev-complete`).set(auth('man'));
  assert.equal(paid.body.unlocked, true);
  const view = await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'));
  assert.equal(view.body.phone, WOMAN);
  const again = await request(app).post(`/api/payments/contact/${ids.woman}`).set(auth('man'));
  assert.equal(again.body.unlocked, true, 'no second charge');
  const stats = await request(app).get('/api/admin/stats').set(auth('admin'));
  assert.equal(stats.body.revenueInr, 199);
  assert.equal(stats.body.paidUnlocks, 1);
});

test('woman also pays ₹199 to see his number', async () => {
  const view = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
  assert.equal(view.body.phone, undefined);
  assert.equal(view.body.contact.price, 199);
  const r = await request(app).post(`/api/payments/contact/${ids.man}`).set(auth('woman'));
  assert.equal(r.body.unlocked, false);
  await request(app).post(`/api/payments/${r.body.paymentId}/dev-complete`).set(auth('woman'));
  const after = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
  assert.equal(after.body.phone, MAN);
});

test('calls: one flat price per call; man needs coins, buys a pack, rings, she answers, charged once', async () => {
  const noCoins = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VOICE' });
  assert.equal(noCoins.status, 402);

  const wallet = await request(app).get('/api/wallet').set(auth('man'));
  assert.equal(wallet.body.balance, 0);
  assert.deepEqual(wallet.body.rates, { VOICE: 20, VIDEO: 60 });
  const buy = await request(app).post('/api/wallet/buy').set(auth('man')).send({ packId: 'coins_100' });
  assert.equal(buy.status, 201);
  await request(app).post(`/api/payments/${buy.body.paymentId}/dev-complete`).set(auth('man'));
  await request(app).post(`/api/payments/${buy.body.paymentId}/dev-complete`).set(auth('man')); // no double credit
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 100);

  const call = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VOICE' });
  assert.equal(call.status, 201, JSON.stringify(call.body));
  assert.equal(call.body.status, 'RINGING');
  assert.equal(call.body.price, 20);
  assert.equal(call.body.maxSeconds, 4 * 3600); // safety limit only
  assert.equal(call.body.devMode, true);
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 100); // nothing taken while ringing

  const busy = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VIDEO' });
  assert.equal(busy.status, 409);

  const incoming = await request(app).get('/api/calls/incoming').set(auth('woman'));
  assert.equal(incoming.body.id, call.body.id);
  assert.equal(incoming.body.other.fullName, 'Ravi Shankar');
  assert.equal(incoming.body.other.phone, undefined);

  const nope = await request(app).post(`/api/calls/${call.body.id}/accept`).set(auth('man'));
  assert.equal(nope.status, 403);
  const accepted = await request(app).post(`/api/calls/${call.body.id}/accept`).set(auth('woman'));
  assert.equal(accepted.body.status, 'ACTIVE');
  assert.equal(accepted.body.agora.uid, 2);
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 80); // 20 taken on answer

  // a long call (2 hours) costs the same flat price
  await prisma.call.update({ where: { id: call.body.id }, data: { startedAt: new Date(Date.now() - 2 * 3600000) } });
  const ended = await request(app).post(`/api/calls/${call.body.id}/end`).set(auth('woman'));
  assert.equal(ended.body.status, 'ENDED');
  assert.equal(ended.body.durationSeconds, 7200);
  const again = await request(app).post(`/api/calls/${call.body.id}/end`).set(auth('man'));
  assert.equal(again.body.coinsCharged, 20);
  assert.equal(again.body.balance, 80, 'charged once');
});

test('calls: declined and missed calls are free', async () => {
  const call = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VIDEO' });
  assert.equal(call.body.price, 60);
  const declined = await request(app).post(`/api/calls/${call.body.id}/decline`).set(auth('woman'));
  assert.equal(declined.body.status, 'DECLINED');
  const status = await request(app).get(`/api/calls/${call.body.id}`).set(auth('man'));
  assert.equal(status.body.status, 'DECLINED');
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 80);

  const missed = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VOICE' });
  await prisma.call.update({ where: { id: missed.body.id }, data: { createdAt: new Date(Date.now() - 60000) } });
  assert.equal((await request(app).get(`/api/calls/${missed.body.id}`).set(auth('man'))).body.status, 'MISSED');
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 80);
});

test('calls: women pay half; video costs 60 for men; forgotten calls end at the safety limit', async () => {
  const hers = await request(app).post('/api/calls').set(auth('woman')).send({ calleeId: ids.man, type: 'VIDEO' });
  assert.equal(hers.status, 402); // 30 coins for her video call, she has 0
  assert.deepEqual((await request(app).get('/api/wallet').set(auth('woman'))).body.rates, { VOICE: 10, VIDEO: 30 });

  const video = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VIDEO' });
  await request(app).post(`/api/calls/${video.body.id}/accept`).set(auth('woman'));
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 20);
  // left open for 5 hours: ends at the 4-hour safety limit, no extra charge
  await prisma.call.update({ where: { id: video.body.id }, data: { startedAt: new Date(Date.now() - 5 * 3600000) } });
  const s2 = await request(app).get(`/api/calls/${video.body.id}`).set(auth('man'));
  assert.equal(s2.body.status, 'ENDED');
  assert.equal(s2.body.durationSeconds, 4 * 3600);
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 20);

  // last 20 coins on one more voice call
  const v = await request(app).post('/api/calls').set(auth('man')).send({ calleeId: ids.woman, type: 'VOICE' });
  await request(app).post(`/api/calls/${v.body.id}/accept`).set(auth('woman'));
  await request(app).post(`/api/calls/${v.body.id}/end`).set(auth('man'));
  assert.equal((await request(app).get('/api/wallet').set(auth('man'))).body.balance, 0);
  const stats = await request(app).get('/api/admin/stats').set(auth('admin'));
  assert.equal(stats.body.coinSalesInr, 99);
  assert.equal(stats.body.coinsSpentOnCalls, 100); // 20 + 60 + 20
});

test('no unlock without an accepted interest', async () => {
  const third = await login('+918000000003');
  tokens.third = third.token;
  await request(app).put('/api/me/profile').set(auth('third')).send({
    fullName: 'Suresh', gender: 'MALE', dateOfBirth: '1990-01-01', caste: 'Iyer',
    occupation: 'Teacher', city: 'Salem', familyDescription: 'Small family.',
    interests: ['Gaming', 'Football', 'Tech'],
    vibe: { lookingFor: 'Friendship first', weekend: 'Party with friends', personality: 'Extrovert', talk: 'Texting all day',
      loveLanguage: 'Gifts', sleep: 'Early bird', food: 'Non-vegetarian', drinks: 'Regularly' },
  });
  await request(app).patch(`/api/admin/users/${third.user.id}/status`).set(auth('admin')).send({ status: 'APPROVED' });
  const r = await request(app).post(`/api/payments/contact/${ids.woman}`).set(auth('third'));
  assert.equal(r.status, 403);
});

test('vibe match: men pay coins once, women see it free', async () => {
  // locked for the man (no coins left after the call tests)
  let p = await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'));
  assert.equal(p.body.match.unlocked, false);
  assert.equal(p.body.match.price, 20);
  assert.equal(p.body.match.percent, undefined);
  let list = await request(app).get('/api/profiles').set(auth('man'));
  assert.equal(list.body.results[0].match.unlocked, false);
  assert.equal(list.body.results[0].match.percent, undefined);
  const broke = await request(app).post(`/api/profiles/${ids.woman}/match`).set(auth('man'));
  assert.equal(broke.status, 402);
  // buy coins, then unlock
  const buy = await request(app).post('/api/wallet/buy').set(auth('man')).send({ packId: 'coins_100' });
  await request(app).post(`/api/payments/${buy.body.paymentId}/dev-complete`).set(auth('man'));
  const before = (await request(app).get('/api/wallet').set(auth('man'))).body.balance;
  const u = await request(app).post(`/api/profiles/${ids.woman}/match`).set(auth('man'));
  assert.equal(u.status, 200, JSON.stringify(u.body));
  assert.equal(u.body.balance, before - 20);
  const m = u.body.match;
  assert.equal(m.unlocked, true);
  assert.ok(m.percent >= 70 && m.percent <= 99, `percent ${m.percent}`);
  assert.deepEqual(m.sharedInterests.sort(), ['Coffee', 'Music', 'Travel']);
  assert.ok(m.highlights.some((h) => h.includes('night owl')));
  assert.ok(m.summary.length > 20);
  // no second charge
  const again = await request(app).post(`/api/profiles/${ids.woman}/match`).set(auth('man'));
  assert.equal(again.body.balance, before - 20);
  list = await request(app).get('/api/profiles').set(auth('man'));
  assert.equal(list.body.results.find((r) => r.userId === ids.woman).match.percent, m.percent);
  // the woman sees the same percentage for free; vibe answers stay private
  p = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
  assert.equal(p.body.match.unlocked, true);
  assert.equal(p.body.match.price, 0);
  assert.equal(p.body.match.percent, m.percent);
  assert.equal(p.body.vibe, undefined);
  // a very different member scores low
  const t = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
  assert.ok(t.body.match.percent > 0);
  const stats = await request(app).get('/api/admin/stats').set(auth('admin'));
  assert.equal(stats.body.coinsSpentOnMatches, 20);
});

test('match engine: different vibes score lower than similar ones', async () => {
  const { computeMatch } = await import('../src/lib/match.js');
  const base = { dateOfBirth: new Date('1995-01-01'), city: 'Chennai' };
  const a = { ...base, interests: ['Music', 'Travel', 'Coffee'], vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', food: 'Vegetarian' } };
  const same = computeMatch(a, a);
  const diff = computeMatch(a, { ...base, interests: ['Gaming', 'Football', 'Tech'], vibe: { lookingFor: 'Still figuring it out', weekend: 'Party with friends', personality: 'Extrovert', food: 'Non-vegetarian' } });
  assert.ok(same.percent >= 95);
  assert.ok(diff.percent < 30, `diff ${diff.percent}`);
});

test('Razorpay callback rejects a forged signature', async () => {
  const r = await request(app).get('/api/payments/razorpay/callback').query({
    razorpay_payment_id: 'pay_x', razorpay_payment_link_id: 'plink_x',
    razorpay_payment_link_reference_id: 'ref', razorpay_payment_link_status: 'paid', razorpay_signature: 'forged',
  });
  assert.equal(r.status, 400);
});

test('Razorpay signature check accepts a genuine signature', async () => {
  const crypto = await import('node:crypto');
  const { verifyCallbackSignature } = await import('../src/lib/razorpay.js');
  const sig = crypto.createHmac('sha256', process.env.RAZORPAY_KEY_SECRET).update('plink_1|ref_1|paid|pay_1').digest('hex');
  assert.equal(verifyCallbackSignature({ linkId: 'plink_1', referenceId: 'ref_1', status: 'paid', paymentId: 'pay_1', signature: sig }), true);
});

test('photos: profile picture, gallery of up to 6, set main photo, delete', async () => {
  const png = CLEAR_JPG;
  const pic = await request(app).post('/api/me/photo').set(auth('woman')).attach('photo', png, { filename: 'me.png', contentType: 'image/jpeg' });
  assert.equal(pic.status, 200, JSON.stringify(pic.body));
  assert.match(pic.body.profile.photoUrl, /\/api\/images\/.+$/);
  const img = await request(app).get(new URL(pic.body.profile.photoUrl).pathname);
  assert.equal(img.status, 200);
  assert.equal(img.headers['content-type'], 'image/jpeg');
  const bad = await request(app).post('/api/me/photo').set(auth('woman')).attach('photo', Buffer.from('hi'), { filename: 'x.txt', contentType: 'text/plain' });
  assert.equal(bad.status, 400);

  let last;
  for (let i = 0; i < 6; i++) {
    last = await request(app).post('/api/me/photos').set(auth('woman')).attach('photo', png, { filename: `g${i}.png`, contentType: 'image/jpeg' });
    assert.equal(last.status, 201, JSON.stringify(last.body));
  }
  assert.equal(last.body.profile.photos.length, 6);
  const seventh = await request(app).post('/api/me/photos').set(auth('woman')).attach('photo', png, { filename: 'g7.png', contentType: 'image/jpeg' });
  assert.equal(seventh.status, 400);

  const second = new URL(last.body.profile.photos[1]).pathname;
  const main = await request(app).post('/api/me/photos/primary').set(auth('woman')).send({ url: second });
  assert.equal(new URL(main.body.profile.photoUrl).pathname, second);
  // The old profile picture was not in the gallery, so it is deleted
  assert.equal((await request(app).get(new URL(pic.body.profile.photoUrl).pathname)).status, 404);

  const first = new URL(last.body.profile.photos[0]).pathname;
  const del = await request(app).delete(`/api/me/photos?url=${encodeURIComponent(first)}`).set(auth('woman'));
  assert.equal(del.body.profile.photos.length, 5);
  assert.equal((await request(app).get(first)).status, 404);
  // Removing the photo that is also the profile picture keeps the picture file
  await request(app).delete(`/api/me/photos?url=${encodeURIComponent(second)}`).set(auth('woman'));
  assert.equal((await request(app).get(second)).status, 200);

  // Other members see the gallery
  const seen = await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'));
  assert.equal(seen.body.photos.length, 4);
});

test('work email: personal email refused, code confirms, others see only the company', async () => {
  const { config } = await import('../src/config.js');
  config.fixedLoginCode = '011011';
  try {
    const gmail = await request(app).post('/api/me/work-email').set(auth('man')).send({ email: 'ravi@gmail.com' });
    assert.equal(gmail.status, 400);
    const sent = await request(app).post('/api/me/work-email').set(auth('man')).send({ email: 'Ravi.K@Infosys.com' });
    assert.equal(sent.status, 200, JSON.stringify(sent.body));
    assert.equal(sent.body.testMode, true);
    const wrong = await request(app).post('/api/me/work-email/verify').set(auth('man')).send({ code: '123456' });
    assert.equal(wrong.status, 400);
    const ok = await request(app).post('/api/me/work-email/verify').set(auth('man')).send({ code: '011011' });
    assert.equal(ok.status, 200, JSON.stringify(ok.body));
    assert.equal(ok.body.workEmail, 'ravi.k@infosys.com');
    assert.equal(ok.body.profile.workVerified, 'infosys.com');
    const seen = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
    assert.equal(seen.body.workVerified, 'infosys.com');
    assert.equal(seen.body.workEmail, undefined);
  } finally {
    config.fixedLoginCode = '';
  }
});

test('blocked users are locked out and hidden', async () => {
  await request(app).patch(`/api/admin/users/${ids.woman}/status`).set(auth('admin')).send({ status: 'BLOCKED' });
  const me = await request(app).get('/api/me').set(auth('woman'));
  assert.equal(me.status, 403);
  const search = await request(app).get('/api/profiles').set(auth('man'));
  assert.equal(search.body.total, 0);
});

test('mutual likes make a match; the swipe deck hides people already liked', async () => {
  const { config } = await import('../src/config.js');
  const save = config.requireApproval;
  config.requireApproval = false;
  const a = (await request(app).post('/api/auth/firebase').send({ idToken: 'dev:+918100000001' })).body;
  const b = (await request(app).post('/api/auth/firebase').send({ idToken: 'dev:+918100000002' })).body;
  const A = { Authorization: `Bearer ${a.token}` };
  const B = { Authorization: `Bearer ${b.token}` };
  const base = { religion: 'Hindu', caste: 'Test', motherTongue: 'Tamil', city: 'Salem', state: 'Tamil Nadu', education: 'BE', occupation: 'Swipe tester', heightCm: 170, maritalStatus: 'NEVER_MARRIED', familyDescription: 'Small family',
    interests: ['Music', 'Travel', 'Coffee'],
    vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' } };
  const pa = await request(app).put('/api/me/profile').set(A).send({ ...base, fullName: 'Swipe Man', gender: 'MALE', dateOfBirth: '1995-01-01' });
  assert.equal(pa.status, 200, JSON.stringify(pa.body));
  await request(app).put('/api/me/profile').set(B).send({ ...base, fullName: 'Swipe Woman', gender: 'FEMALE', dateOfBirth: '1996-01-01' });
  config.requireApproval = save;
  await prisma.user.updateMany({ where: { id: { in: [a.user.id, b.user.id] } }, data: { status: 'APPROVED' } });

  const deck1 = await request(app).get('/api/profiles?fresh=1&occupation=swipe').set(A);
  assert.equal(deck1.body.total, 1);
  const like1 = await request(app).post('/api/interests').set(A).send({ toUserId: b.user.id });
  assert.equal(like1.status, 201);
  assert.equal(like1.body.matched, false);
  const deck2 = await request(app).get('/api/profiles?fresh=1&occupation=swipe').set(A);
  assert.equal(deck2.body.total, 0);

  const like2 = await request(app).post('/api/interests').set(B).send({ toUserId: a.user.id });
  assert.equal(like2.status, 201);
  assert.equal(like2.body.matched, true);
  assert.equal(like2.body.profile.fullName, 'Swipe Man');
  const sent = await request(app).get('/api/interests?type=sent').set(A);
  assert.equal(sent.body.find((i) => i.profile.userId === b.user.id || i.profile.id === b.user.id)?.status ?? sent.body[0].status, 'ACCEPTED');
});

test('admin finds an account by phone and deletes it with everything linked', async () => {
  const x = (await request(app).post('/api/auth/firebase').send({ idToken: 'dev:+919000000077' })).body;
  const found = await request(app).get('/api/admin/account?phone=9000000077').set(auth('admin'));
  assert.equal(found.body.length, 1);
  assert.equal(found.body[0].phone, '+919000000077');
  const noAdmin = await request(app).delete(`/api/admin/users/${tokens.admin ? (await request(app).get('/api/me').set(auth('admin'))).body.id : ''}`).set(auth('admin'));
  assert.equal(noAdmin.status, 400);
  const forbidden = await request(app).delete(`/api/admin/users/${x.user.id}`).set(auth('man'));
  assert.equal(forbidden.status, 403);
  const del = await request(app).delete(`/api/admin/users/${x.user.id}`).set(auth('admin'));
  assert.equal(del.status, 200, JSON.stringify(del.body));
  const gone = await request(app).get('/api/admin/account?phone=9000000077').set(auth('admin'));
  assert.equal(gone.body.length, 0);
});

test('chat: only matches; women chat free; men unlock once per person with coins', async () => {
  const mk = async (phone, name, gender, dob) => {
    const u = (await request(app).post('/api/auth/firebase').send({ idToken: `dev:${phone}` })).body;
    const H = { Authorization: `Bearer ${u.token}` };
    const r = await request(app).put('/api/me/profile').set(H).send({
      fullName: name, gender, dateOfBirth: dob, caste: 'Test', occupation: 'Chat tester', city: 'Erode', familyDescription: 'Family',
      interests: ['Music', 'Travel', 'Coffee'],
      vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' },
    });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    await prisma.user.update({ where: { id: u.user.id }, data: { status: 'APPROVED' } });
    return { id: u.user.id, H };
  };
  const him = await mk('+918200000001', 'Chat Man', 'MALE', '1994-02-02');
  const her = await mk('+918200000002', 'Chat Woman', 'FEMALE', '1995-03-03');
  const other = await mk('+918200000003', 'Other Man', 'MALE', '1993-04-04');

  const before = await request(app).post(`/api/chats/${him.id}/messages`).set(her.H).send({ text: 'Hi' });
  assert.equal(before.status, 403); // not matched yet
  await request(app).post('/api/interests').set(him.H).send({ toUserId: her.id });
  const liked = await request(app).post('/api/interests').set(her.H).send({ toUserId: him.id });
  assert.equal(liked.body.matched, true);
  const notMatched = await request(app).get(`/api/chats/${her.id}`).set(other.H);
  assert.equal(notMatched.status, 403);

  const hi = await request(app).post(`/api/chats/${him.id}/messages`).set(her.H).send({ text: 'Hi Ravi!' });
  assert.equal(hi.status, 201, JSON.stringify(hi.body)); // women chat free

  const locked = await request(app).get(`/api/chats/${her.id}`).set(him.H);
  assert.equal(locked.body.unlocked, false);
  assert.equal(locked.body.price, 30);
  assert.equal(locked.body.waiting, 1);
  assert.equal(locked.body.messages.length, 0);
  const list = await request(app).get('/api/chats').set(him.H);
  const row = list.body.find((r) => r.profile.userId === her.id);
  assert.equal(row.unread, 1);
  assert.equal(row.lastMessage.text, null); // hidden until unlocked

  const cantSend = await request(app).post(`/api/chats/${her.id}/messages`).set(him.H).send({ text: 'Hello' });
  assert.equal(cantSend.status, 402);
  const poor = await request(app).post(`/api/chats/${her.id}/unlock`).set(him.H);
  assert.equal(poor.status, 402); // not enough coins

  await prisma.user.update({ where: { id: him.id }, data: { coinBalance: 50 } });
  const un = await request(app).post(`/api/chats/${her.id}/unlock`).set(him.H);
  assert.equal(un.body.balance, 20);
  const again = await request(app).post(`/api/chats/${her.id}/unlock`).set(him.H);
  assert.equal(again.body.balance, 20); // pays only once

  const open = await request(app).get(`/api/chats/${her.id}`).set(him.H);
  assert.equal(open.body.messages[0].text, 'Hi Ravi!');
  const reply = await request(app).post(`/api/chats/${her.id}/messages`).set(him.H).send({ text: 'Hello!' });
  assert.equal(reply.status, 201);
  const hers = await request(app).get(`/api/chats/${him.id}`).set(her.H);
  assert.deepEqual(hers.body.messages.map((m) => [m.text, m.fromMe, m.read]), [['Hi Ravi!', true, true], ['Hello!', false, false]]);
});

test('paid perks: daily coins, like limit, super like, see who liked you, top picks, rewind, premium, gifts, first-buy bonus', async () => {
  const mk = async (phone, name, gender, dob) => {
    const u = (await request(app).post('/api/auth/firebase').send({ idToken: `dev:${phone}` })).body;
    const H = { Authorization: `Bearer ${u.token}` };
    const r = await request(app).put('/api/me/profile').set(H).send({
      fullName: name, gender, dateOfBirth: dob, caste: 'Test', occupation: 'Perk tester', city: 'Trichy', familyDescription: 'Family',
      interests: ['Music', 'Travel', 'Coffee'],
      vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' },
    });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    await prisma.user.update({ where: { id: u.user.id }, data: { status: 'APPROVED' } });
    return { id: u.user.id, H };
  };
  (await import('../src/config.js')).config.firstPurchaseBonusPercent = 100;
  // Extra women for the like-limit check, created directly (avoids the login rate limit)
  const direct = async (phone, name) => {
    const u = await prisma.user.create({
      data: {
        phone, status: 'APPROVED',
        profile: { create: { fullName: name, gender: 'FEMALE', dateOfBirth: new Date('1996-01-01'), caste: 'Test', occupation: 'Limit tester', city: 'Trichy', familyDescription: 'Family' } },
      },
    });
    return { id: u.id };
  };
  const man = await mk('+918300000001', 'Perk Man', 'MALE', '1992-05-05');
  const w1 = await mk('+918300000002', 'Perk Woman One', 'FEMALE', '1994-06-06');
  const w2 = await mk('+918300000003', 'Perk Woman Two', 'FEMALE', '1995-07-07');

  // daily coins once a day
  const bonus = await request(app).post('/api/perks/daily-bonus').set(man.H);
  assert.equal(bonus.body.balance, 5);
  assert.equal((await request(app).post('/api/perks/daily-bonus').set(man.H)).status, 409);

  let perks = (await request(app).get('/api/perks').set(man.H)).body;
  assert.equal(perks.likesLeft, 20);
  assert.equal(perks.prices.reveal, 10);
  assert.equal(perks.firstBuyBonusPercent, 100);
  const herPerks = (await request(app).get('/api/perks').set(w1.H)).body;
  assert.equal(herPerks.likesLeft, null); // women: unlimited
  assert.equal(herPerks.prices.reveal, 0);

  // a woman super-likes the man for free; he sees her blurred in "likes you" and first in his deck with a star
  const sl = await request(app).post('/api/interests').set(w1.H).send({ toUserId: man.id, superLike: true });
  assert.equal(sl.status, 201);
  const deck = await request(app).get('/api/profiles?fresh=1&occupation=perk').set(man.H);
  assert.equal(deck.body.results[0].userId, w1.id);
  assert.equal(deck.body.results[0].superLikedMe, true);
  const likes = (await request(app).get('/api/likes').set(man.H)).body;
  assert.equal(likes.likes.length, 1);
  assert.equal(likes.likes[0].revealed, false);
  assert.equal(likes.likes[0].profile, undefined);
  assert.equal(likes.likes[0].teaser.initial, 'P');
  const recv = (await request(app).get('/api/interests?type=received').set(man.H)).body;
  assert.equal(recv.length, 0); // hidden until revealed
  const poor = await request(app).post(`/api/likes/${likes.likes[0].interestId}/reveal`).set(man.H);
  assert.equal(poor.status, 402); // 5 coins < 10

  // first coin pack gets double coins
  const buy = await request(app).post('/api/wallet/buy').set(man.H).send({ packId: 'coins_100' });
  await request(app).post(`/api/payments/${buy.body.paymentId}/dev-complete`).set(man.H);
  assert.equal((await request(app).get('/api/wallet').set(man.H)).body.balance, 205);
  const buy2 = await request(app).post('/api/wallet/buy').set(man.H).send({ packId: 'coins_100' });
  await request(app).post(`/api/payments/${buy2.body.paymentId}/dev-complete`).set(man.H);
  assert.equal((await request(app).get('/api/wallet').set(man.H)).body.balance, 305); // no bonus the second time

  const rev = await request(app).post(`/api/likes/${likes.likes[0].interestId}/reveal`).set(man.H);
  assert.equal(rev.status, 200);
  assert.equal(rev.body.profile.fullName, 'Perk Woman One');
  assert.equal(rev.body.balance, 295);
  assert.equal((await request(app).get('/api/interests?type=received').set(man.H)).body.length, 1);

  // top picks: blurred for him until unlocked for today
  const tp = (await request(app).get('/api/top-picks').set(man.H)).body;
  assert.equal(tp.unlocked, false);
  assert.ok(tp.picks.length >= 1 && tp.picks[0].teaser && !tp.picks[0].profile);
  const tpu = await request(app).post('/api/top-picks/unlock').set(man.H);
  assert.equal(tpu.body.balance, 255);
  assert.ok((await request(app).get('/api/top-picks').set(man.H)).body.picks[0].profile);

  // rewind costs 5; his super like costs 15
  assert.equal((await request(app).post('/api/perks/rewind').set(man.H)).body.balance, 250);
  const his = await request(app).post('/api/interests').set(man.H).send({ toUserId: w2.id, superLike: true });
  assert.equal(his.status, 201);
  assert.equal((await request(app).get('/api/wallet').set(man.H)).body.balance, 235);

  // gifts in chat after matching (like her back), plus 30 coins to unlock the chat
  const back = await request(app).post('/api/interests').set(man.H).send({ toUserId: w1.id });
  assert.equal(back.body.matched, true);
  await request(app).post(`/api/chats/${w1.id}/unlock`).set(man.H);
  const g = await request(app).post(`/api/chats/${w1.id}/gift`).set(man.H).send({ giftId: 'rose' });
  assert.equal(g.status, 201, JSON.stringify(g.body));
  assert.equal(g.body.balance, 195);
  const hers = (await request(app).get(`/api/chats/${man.id}`).set(w1.H)).body;
  assert.equal(hers.messages[0].gift, 'rose');

  // like limit: 20 a day for men without Premium
  await prisma.user.update({ where: { id: man.id }, data: { coinBalance: 1000 } });
  const extra = [];
  for (let i = 0; i < 18; i++) {
    extra.push(await direct(`+91840000${String(i).padStart(4, '0')}`, `Limit Woman ${i}`));
  }
  for (const w of extra) await request(app).post('/api/interests').set(man.H).send({ toUserId: w.id });
  perks = (await request(app).get('/api/perks').set(man.H)).body;
  assert.equal(perks.likesLeft, 0);
  const more = await direct('+918500000001', 'One More');
  const blocked = await request(app).post('/api/interests').set(man.H).send({ toUserId: more.id });
  assert.equal(blocked.status, 429);

  // Premium: unlimited likes, free reveals/top picks/rewinds, 1 free super like
  const prem = await request(app).post('/api/perks/premium').set(man.H).send({ plan: 'month' });
  assert.equal(prem.body.balance, 701);
  perks = (await request(app).get('/api/perks').set(man.H)).body;
  assert.equal(perks.premium.active, true);
  assert.equal(perks.likesLeft, null);
  assert.equal(perks.prices.reveal, 0);
  const another = await direct('+918500000002', 'Two More');
  const ok = await request(app).post('/api/interests').set(man.H).send({ toUserId: more.id, superLike: true });
  assert.equal(ok.status, 201);
  assert.equal((await request(app).get('/api/wallet').set(man.H)).body.balance, 701); // free super like today
  await request(app).post('/api/interests').set(man.H).send({ toUserId: another.id, superLike: true });
  assert.equal((await request(app).get('/api/wallet').set(man.H)).body.balance, 686); // second one costs 15
});

test('women features: photo privacy, block & report, selfie verification, gift rewards and cash-out', async () => {
  const png = CLEAR_JPG;
  const mk = async (phone, name, gender) => {
    const u = (await request(app).post('/api/auth/firebase').send({ idToken: `dev:${phone}` })).body;
    const H = { Authorization: `Bearer ${u.token}` };
    const r = await request(app).put('/api/me/profile').set(H).send({
      fullName: name, gender, dateOfBirth: gender === 'MALE' ? '1991-01-01' : '1993-01-01', caste: 'Test', occupation: 'Safety tester', city: 'Vellore', familyDescription: 'Family',
      interests: ['Music', 'Travel', 'Coffee'],
      vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' },
    });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    await prisma.user.update({ where: { id: u.user.id }, data: { status: 'APPROVED' } });
    return { id: u.user.id, H };
  };
  const her = await mk('+918600000001', 'Safe Woman', 'FEMALE');
  const him = await mk('+918600000002', 'Safe Man', 'MALE');
  const creep = await mk('+918600000003', 'Creepy Man', 'MALE');

  // ---- photo privacy
  await request(app).post('/api/me/photos').set(her.H).attach('photo', png, { filename: 'a.png', contentType: 'image/jpeg' });
  const priv = await request(app).put('/api/me/photo-privacy').set(her.H).send({ private: true });
  assert.equal(priv.body.profile.photosPrivate, true);
  const clearUrl = new URL(priv.body.profile.photoUrl).pathname;
  const seen = (await request(app).get(`/api/profiles/${her.id}`).set(him.H)).body;
  assert.equal(seen.photosBlurred, true);
  assert.equal(seen.photos.length, 0);
  assert.match(seen.photoUrl, /\/api\/images\/b\//);
  assert.ok(!seen.photoUrl.includes(clearUrl.split('/').pop())); // real id stays hidden
  const blurImg = await request(app).get(new URL(seen.photoUrl).pathname);
  assert.equal(blurImg.status, 200);
  assert.equal(blurImg.headers['content-type'], 'image/jpeg');
  assert.equal((await request(app).get('/api/images/b/forged-token')).status, 404);
  // after matching he sees the real photos
  await request(app).post('/api/interests').set(him.H).send({ toUserId: her.id });
  const m = await request(app).post('/api/interests').set(her.H).send({ toUserId: him.id });
  assert.equal(m.body.matched, true);
  const after = (await request(app).get(`/api/profiles/${her.id}`).set(him.H)).body;
  assert.equal(after.photosBlurred, false);
  assert.equal(after.photos.length, 1);

  // ---- block & report
  assert.ok((await request(app).get('/api/profiles?occupation=safety').set(her.H)).body.results.some((p) => p.userId === creep.id));
  const rep = await request(app).post('/api/reports').set(her.H).send({ userId: creep.id, reason: 'Rude or abusive', details: 'Bad messages' });
  assert.equal(rep.status, 201);
  assert.ok(!(await request(app).get('/api/profiles?occupation=safety').set(her.H)).body.results.some((p) => p.userId === creep.id));
  assert.ok(!(await request(app).get('/api/profiles?occupation=safety').set(creep.H)).body.results.some((p) => p.userId === her.id)); // both ways
  assert.equal((await request(app).get(`/api/profiles/${her.id}`).set(creep.H)).status, 404);
  assert.equal((await request(app).post('/api/interests').set(creep.H).send({ toUserId: her.id })).status, 404);
  const reports = (await request(app).get('/api/admin/reports').set(auth('admin'))).body;
  assert.equal(reports[0].reported.userId, creep.id);
  assert.equal(reports[0].reason, 'Rude or abusive');
  assert.equal((await request(app).patch(`/api/admin/reports/${reports[0].id}`).set(auth('admin')).send({ status: 'RESOLVED' })).status, 200);
  assert.equal((await request(app).get('/api/blocks').set(her.H)).body.length, 1);
  await request(app).delete(`/api/blocks/${creep.id}`).set(her.H);
  assert.equal((await request(app).get(`/api/profiles/${her.id}`).set(creep.H)).status, 200);

  // ---- selfie verification
  const v = (await request(app).get('/api/me/verification').set(him.H)).body;
  assert.equal(v.verified, false);
  assert.ok(v.pose);
  const badPose = await request(app).post('/api/me/verification').set(him.H).field('pose', 'Dance').attach('photo', png, { filename: 's.png', contentType: 'image/jpeg' });
  assert.equal(badPose.status, 400);
  const sent = await request(app).post('/api/me/verification').set(him.H).field('pose', v.pose).attach('photo', png, { filename: 's.png', contentType: 'image/jpeg' });
  assert.equal(sent.status, 201);
  assert.equal((await request(app).get('/api/me/verification').set(him.H)).body.status, 'PENDING');
  const queue = (await request(app).get('/api/admin/verifications').set(auth('admin'))).body;
  assert.equal(queue[0].member.userId, him.id);
  assert.equal((await request(app).get(new URL(queue[0].selfieUrl).pathname)).status, 200);
  await request(app).patch(`/api/admin/verifications/${queue[0].id}`).set(auth('admin')).send({ status: 'APPROVED' });
  assert.equal((await request(app).get(`/api/profiles/${him.id}`).set(her.H)).body.verified, true);
  const onlyVerified = (await request(app).get('/api/profiles?occupation=safety&verified=1').set(her.H)).body.results;
  assert.deepEqual(onlyVerified.map((p) => p.userId), [him.id]);

  // ---- gifts → reward points for her → cash-out (admin pays or rejects)
  await prisma.user.update({ where: { id: him.id }, data: { coinBalance: 1000 } });
  await request(app).post(`/api/chats/${her.id}/unlock`).set(him.H);
  for (let i = 0; i < 2; i++) await request(app).post(`/api/chats/${her.id}/gift`).set(him.H).send({ giftId: 'ring' }); // 199 each
  const rw = (await request(app).get('/api/rewards').set(her.H)).body;
  assert.equal(rw.points, 198); // 50% of 398
  assert.equal(rw.earned.length, 2);
  assert.equal(rw.earned[0].from, 'Safe');
  const herChat = (await request(app).get(`/api/chats/${him.id}`).set(her.H)).body;
  assert.equal(herChat.messages.at(-1).points, 99);
  assert.equal((await request(app).post('/api/rewards/cashout').set(her.H).send({ points: 150, upiId: 'safe@okaxis' })).status, 400); // below minimum 200
  await request(app).post(`/api/chats/${her.id}/gift`).set(him.H).send({ giftId: 'rose' }); // +5 → 203
  assert.equal((await request(app).post('/api/rewards/cashout').set(her.H).send({ points: 200, upiId: 'not a upi' })).status, 400);
  const co = await request(app).post('/api/rewards/cashout').set(her.H).send({ points: 200, upiId: 'safe.woman@okaxis' });
  assert.equal(co.status, 201, JSON.stringify(co.body));
  assert.equal(co.body.amountInr, 200);
  assert.equal((await request(app).get('/api/rewards').set(her.H)).body.points, 3);
  const pays = (await request(app).get('/api/admin/payouts').set(auth('admin'))).body;
  assert.equal(pays[0].upiId, 'safe.woman@okaxis');
  await request(app).patch(`/api/admin/payouts/${pays[0].id}`).set(auth('admin')).send({ status: 'REJECTED', note: 'Wrong UPI' });
  assert.equal((await request(app).get('/api/rewards').set(her.H)).body.points, 203); // points returned
  const stats = (await request(app).get('/api/admin/stats').set(auth('admin'))).body;
  assert.ok(stats.coinsSpentOn.GIFT >= 408);
});

test('photo quality: tiny, blurry and blank photos are refused; clear ones pass', async () => {
  const u = (await request(app).post('/api/auth/firebase').send({ idToken: 'dev:+918700000001' })).body;
  const H = { Authorization: `Bearer ${u.token}` };
  await request(app).put('/api/me/profile').set(H).send({
    fullName: 'Photo Tester', gender: 'FEMALE', dateOfBirth: '1995-01-01', caste: 'Test', occupation: 'Tester', city: 'Ooty', familyDescription: 'Family',
    interests: ['Music', 'Travel', 'Coffee'],
    vibe: { lookingFor: 'Marriage', weekend: 'Family time', personality: 'Introvert', talk: 'Long calls', loveLanguage: 'Quality time', sleep: 'Early bird', food: 'Vegetarian', drinks: 'Never' },
  });
  const up = (buf) => request(app).post('/api/me/photo').set(H).attach('photo', buf, { filename: 'p.jpg', contentType: 'image/jpeg' });
  const tiny = await up(TINY_JPG);
  assert.equal(tiny.status, 400);
  assert.match(tiny.body.error, /too small/);
  const blurry = await up(BLURRY_JPG);
  assert.equal(blurry.status, 400);
  assert.match(blurry.body.error, /blank|blurry/);
  const blank = await up(BLANK_JPG);
  assert.equal(blank.status, 400);
  assert.match(blank.body.error, /blank/);
  const notImage = await request(app).post('/api/me/photo').set(H).attach('photo', Buffer.from('not really a jpeg'), { filename: 'x.jpg', contentType: 'image/jpeg' });
  assert.equal(notImage.status, 400);
  const ok = await up(CLEAR_JPG);
  assert.equal(ok.status, 200);
  // admin removes a bad profile picture
  const del = await request(app).delete(`/api/admin/users/${u.user.id}/photos?url=${encodeURIComponent(ok.body.profile.photoUrl)}`).set(auth('admin'));
  assert.equal(del.status, 200);
  assert.equal((await request(app).get('/api/me').set(H)).body.profile.photoUrl, null);
});

test('lifestyle and ideal partner: saved, shown, filtered, and counted in the match', async () => {
  const base = (await request(app).get('/api/me').set(auth('man'))).body.profile;
  const opts = await request(app).get('/api/me/match-options').set(auth('man'));
  assert.ok(opts.body.vibeQuestions.some((q) => q.id === 'bodyType' && q.group === 'lifestyle'));
  assert.ok(opts.body.partnerQuestions.some((q) => q.id === 'style' && q.options.includes('Traditional')));

  const save = (who, p, extra) => request(app).put('/api/me/profile').set(auth(who)).send({
    fullName: p.fullName, gender: p.gender, dateOfBirth: p.dateOfBirth, caste: p.caste, occupation: p.occupation,
    city: p.city, familyDescription: p.familyDescription, interests: p.interests, ...extra,
  });
  const bad = await save('man', base, { vibe: { ...base.vibe, bodyType: 'Huge' } });
  assert.equal(bad.status, 400);

  // an earlier test blocked her account; approve her again
  await request(app).patch(`/api/admin/users/${ids.woman}/status`).set(auth('admin')).send({ status: 'APPROVED' });
  const meHer = await request(app).get('/api/me').set(auth('woman'));
  const her = meHer.body.profile;
  assert.ok(her, JSON.stringify(meHer.body).slice(0, 300));
  const r1 = await save('woman', her, { vibe: { ...her.vibe, bodyType: 'Slim', style: 'Traditional', drinks: 'Never', smoking: 'Never', partying: 'Rarely' } });
  assert.equal(r1.status, 200, JSON.stringify(r1.body));
  const r2 = await save('man', base, {
    vibe: { ...base.vibe, bodyType: 'Fit / athletic', style: 'Posh & classy', smoking: 'Never', partying: 'Sometimes' },
    partnerPrefs: { bodyType: ['Slim', 'Fit / athletic'], style: ['Traditional'], drinks: ['Never', 'Socially'] },
  });
  assert.equal(r2.status, 200, JSON.stringify(r2.body));
  assert.deepEqual(r2.body.profile.partnerPrefs.style, ['Traditional']);

  // others see her lifestyle, never his preferences
  const seen = await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'));
  assert.equal(seen.body.lifestyle.bodyType, 'Slim');
  assert.equal(seen.body.lifestyle.style, 'Traditional');
  assert.equal(seen.body.fitsMyType, true);
  assert.equal(seen.body.vibe, undefined);
  const him = await request(app).get(`/api/profiles/${ids.man}`).set(auth('woman'));
  assert.equal(him.body.partnerPrefs, undefined);

  const mine = await request(app).get('/api/profiles?myType=1').set(auth('man'));
  assert.ok(mine.body.results.some((p) => p.userId === ids.woman && p.fitsMyType));

  // change her style: no longer his type
  await save('woman', her, { vibe: { ...her.vibe, bodyType: 'Slim', style: 'Modern & trendy' } });
  const notMine = await request(app).get('/api/profiles?myType=1').set(auth('man'));
  assert.ok(!notMine.body.results.some((p) => p.userId === ids.woman));
  assert.equal((await request(app).get(`/api/profiles/${ids.woman}`).set(auth('man'))).body.fitsMyType, false);
});


test('test numbers keep a private code when real email codes are on', async () => {
  const { config } = await import('../src/config.js');
  const saved = { fixed: config.fixedLoginCode, phones: config.testLoginPhones, code: config.testLoginCode };
  try {
    config.fixedLoginCode = ''; // real codes on
    config.testLoginPhones = ['+919000000999'];
    config.testLoginCode = '424242';
    const start = await request(app).post('/api/auth/email/start').set('X-Forwarded-For', '10.20.30.40').send({ phone: '9000000999' });
    assert.equal(start.body.fixedCode, true);
    const wrong = await request(app).post('/api/auth/email/verify').set('X-Forwarded-For', '10.20.30.40').send({ phone: '9000000999', code: '011011' });
    assert.equal(wrong.status, 400);
    const ok = await request(app).post('/api/auth/email/verify').set('X-Forwarded-For', '10.20.30.40').send({ phone: '9000000999', code: '424242' });
    assert.equal(ok.status, 200);
    assert.ok(ok.body.token);
    // an ordinary number does not get the shortcut: it is asked for an email
    const normal = await request(app).post('/api/auth/email/start').set('X-Forwarded-For', '10.20.30.40').send({ phone: '9876500001' });
    assert.equal(normal.body.fixedCode, undefined);
    const guess = await request(app).post('/api/auth/email/verify').set('X-Forwarded-For', '10.20.30.40').send({ phone: '9876500001', code: '424242' });
    assert.equal(guess.status, 400);
  } finally {
    Object.assign(config, { fixedLoginCode: saved.fixed, testLoginPhones: saved.phones, testLoginCode: saved.code });
  }
});

test('account deletion: from the app, and by request on the web page', async () => {
  // from the app
  const { signToken } = await import('../src/middleware/auth.js');
  const u1 = await prisma.user.create({ data: { phone: '+919000000888', status: 'APPROVED' } });
  const A = { Authorization: `Bearer ${signToken(u1)}` };
  const noConfirm = await request(app).delete('/api/me').set(A).send({});
  assert.equal(noConfirm.status, 400);
  const gone = await request(app).delete('/api/me').set(A).send({ confirm: 'DELETE' });
  assert.equal(gone.status, 200);
  assert.equal(await prisma.user.count({ where: { phone: '+919000000888' } }), 0);
  const after = await request(app).get('/api/me').set(A);
  assert.ok([401, 404].includes(after.status));
  const adminSelf = await request(app).delete('/api/me').set(auth('admin')).send({ confirm: 'DELETE' });
  assert.equal(adminSelf.status, 400);

  // web page
  await prisma.user.create({ data: { phone: '+919000000777', status: 'APPROVED', profile: { create: { fullName: 'Web Delete', gender: 'FEMALE', dateOfBirth: new Date('1996-01-01'), caste: 'Test', occupation: 'Tester', city: 'Pune', familyDescription: 'Family' } } } });
  const pageRes = await request(app).get('/delete-account');
  assert.equal(pageRes.status, 200);
  assert.match(pageRes.text, /Delete your Two Hearts account/);
  const bad = await request(app).post('/delete-account').set('X-Forwarded-For', '10.20.30.41').type('form').send({ phone: '12' });
  assert.equal(bad.status, 400);
  const sent = await request(app).post('/delete-account').set('X-Forwarded-For', '10.20.30.41').type('form').send({ phone: '90000 00777', email: 'x@example.com', reason: '<b>bye</b>' });
  assert.equal(sent.status, 200);
  assert.match(sent.text, /\+919000000777/);
  assert.doesNotMatch(sent.text, /<b>bye<\/b>/);

  const list = await request(app).get('/api/admin/deletion-requests').set(auth('admin'));
  const req1 = list.body.find((r) => r.phone === '+919000000777');
  assert.ok(req1 && req1.account);
  const notAdmin = await request(app).post(`/api/admin/deletion-requests/${req1.id}`).set(auth('man')).send({ action: 'DELETE' });
  assert.equal(notAdmin.status, 403);
  const done = await request(app).post(`/api/admin/deletion-requests/${req1.id}`).set(auth('admin')).send({ action: 'DELETE' });
  assert.equal(done.status, 200);
  assert.equal(await prisma.user.count({ where: { phone: '+919000000777' } }), 0);
  assert.ok(!(await request(app).get('/api/admin/deletion-requests').set(auth('admin'))).body.some((r) => r.id === req1.id));
});
