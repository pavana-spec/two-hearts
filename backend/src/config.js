import 'dotenv/config';

const bool = (v, d = false) => (v === undefined ? d : ['1', 'true', 'yes'].includes(String(v).toLowerCase()));

export const config = {
  port: Number(process.env.PORT || 4000),
  isProduction: process.env.NODE_ENV === 'production',
  jwtSecret: process.env.JWT_SECRET || 'change-me-in-production',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '30d',
  // Phone numbers (E.164, e.g. +919876543210) that become admins when they log in.
  adminPhones: (process.env.ADMIN_PHONES || '')
    .split(',')
    .map((p) => p.trim())
    .filter(Boolean),
  // New profiles wait for admin approval before they show in search.
  requireApproval: bool(process.env.REQUIRE_APPROVAL, true),
  // Lets you log in without Firebase while testing ("dev:+919999999999").
  // Always off when NODE_ENV=production.
  devAuthBypass: process.env.NODE_ENV !== 'production' && bool(process.env.DEV_AUTH_BYPASS, false),
  // Firebase service account (JSON string) or path via GOOGLE_APPLICATION_CREDENTIALS.
  firebaseServiceAccount: process.env.FIREBASE_SERVICE_ACCOUNT || '',
  firebaseProjectId: process.env.FIREBASE_PROJECT_ID || '',
  // Temporary: every number logs in with this one code (no SMS or email is sent).
  // Remove it once a real SMS/email OTP service is set up.
  // One shared code for every number (early testing only). Switches off by itself as soon as
  // email login codes are set up (BREVO_API_KEY + EMAIL_FROM): then each member gets their own code.
  fixedLoginCode:
    /^\d{6}$/.test(process.env.FIXED_LOGIN_CODE || '') && !(process.env.BREVO_API_KEY && process.env.EMAIL_FROM)
      ? process.env.FIXED_LOGIN_CODE
      : '',
  // Test numbers (testers, Google Play reviewer) log in with a private code instead of an email code.
  testLoginPhones: (process.env.TEST_LOGIN_PHONES || '')
    .split(',')
    .map((p) => p.trim().replace(/[^\d+]/g, ''))
    .filter(Boolean)
    .map((p) => (/^\d{10}$/.test(p) ? `+91${p}` : p.startsWith('+') ? p : `+${p}`)),
  testLoginCode: /^\d{6}$/.test(process.env.TEST_LOGIN_CODE || '') ? process.env.TEST_LOGIN_CODE : '',
  // Email OTP login (free): codes are sent with Brevo's email API.
  brevoApiKey: process.env.BREVO_API_KEY || '',
  emailFrom: process.env.EMAIL_FROM || '',
  emailFromName: process.env.EMAIL_FROM_NAME || 'Two Hearts',
  // Testing only: the code is returned in the response instead of emailed. Off in production.
  emailOtpDevMode: process.env.NODE_ENV !== 'production' && bool(process.env.EMAIL_OTP_DEV_MODE, false),
  uploadDir: process.env.UPLOAD_DIR || 'uploads',
  publicBaseUrl: process.env.PUBLIC_BASE_URL || '',
  corsOrigins: (process.env.CORS_ORIGINS || '*').split(',').map((s) => s.trim()),
  // Price to see one member's phone number, by the viewer's gender (in rupees). 0 = free.
  contactPriceMale: Number(process.env.CONTACT_PRICE_MALE_INR ?? 199),
  contactPriceFemale: Number(process.env.CONTACT_PRICE_FEMALE_INR ?? 199),
  // Coin packs "coins:price_in_rupees", comma separated.
  coinPacks: (process.env.COIN_PACKS || '100:99,300:249,1000:699')
    .split(',')
    .map((p) => p.trim().split(':').map(Number))
    .filter(([c, r]) => c > 0 && r > 0)
    .map(([coins, priceInr]) => ({ id: `coins_${coins}`, coins, priceInr })),
  // Flat coins per call (talk as long as you like), by the CALLER's gender. Charged only when answered.
  callRates: {
    MALE: { VOICE: Number(process.env.CALL_PRICE_VOICE_MALE ?? 20), VIDEO: Number(process.env.CALL_PRICE_VIDEO_MALE ?? 60) },
    // Women pay half the men's price (chat is free for women)
    FEMALE: { VOICE: Number(process.env.CALL_PRICE_VOICE_FEMALE ?? 10), VIDEO: Number(process.env.CALL_PRICE_VIDEO_FEMALE ?? 30) },
  },
  // Safety limit only (forgotten or stuck calls end after this). Not a paid limit.
  callMaxSeconds: Number(process.env.CALL_MAX_MINUTES ?? 240) * 60,
  ringTimeoutSeconds: 45,
  // Vibe match: coins to see the match with one profile (0 = free)
  matchPriceMale: Number(process.env.MATCH_PRICE_COINS_MALE ?? 20),
  matchPriceFemale: Number(process.env.MATCH_PRICE_COINS_FEMALE ?? 0),
  // Chat: coins to unlock chatting with one matched person (once per person). 0 = free.
  chatPriceMale: Number(process.env.CHAT_PRICE_COINS_MALE ?? 30),
  chatPriceFemale: Number(process.env.CHAT_PRICE_COINS_FEMALE ?? 0),
  // ----- Paid perks (prices in coins; women get these free unless noted) -----
  freeLikesPerDayMale: Number(process.env.FREE_LIKES_PER_DAY_MALE ?? 20), // Premium: unlimited
  revealLikePriceMale: Number(process.env.REVEAL_LIKE_PRICE_MALE ?? 10), // see one person who liked you
  superLikePriceMale: Number(process.env.SUPER_LIKE_PRICE_MALE ?? 15), // Premium: 1 free a day
  rewindPriceMale: Number(process.env.REWIND_PRICE_MALE ?? 5),
  topPicksPriceMale: Number(process.env.TOP_PICKS_PRICE_MALE ?? 40), // today's 5 best matches
  topPicksCount: 5,
  premiumPlans: [
    { id: 'week', days: 7, coins: Number(process.env.PREMIUM_WEEK_COINS ?? 99) },
    { id: 'month', days: 30, coins: Number(process.env.PREMIUM_MONTH_COINS ?? 299) },
  ],
  dailyBonusCoins: Number(process.env.DAILY_BONUS_COINS ?? 5),
  firstPurchaseBonusPercent: Number(process.env.FIRST_PURCHASE_BONUS_PERCENT ?? 100), // double coins on the first pack
  // Women earn reward points from gifts they receive, and can cash them out to UPI (admin pays)
  giftRewardPercent: Number(process.env.GIFT_REWARD_PERCENT ?? 50), // % of the gift's coins
  rupeesPerRewardPoint: Number(process.env.RUPEES_PER_REWARD_POINT ?? 1),
  minCashoutPoints: Number(process.env.MIN_CASHOUT_POINTS ?? 200),
  // Gifts anyone can send in chat (everyone pays)
  gifts: [
    { id: 'rose', name: 'Rose', emoji: '🌹', coins: 10 },
    { id: 'chocolate', name: 'Chocolates', emoji: '🍫', coins: 25 },
    { id: 'teddy', name: 'Teddy bear', emoji: '🧸', coins: 50 },
    { id: 'ring', name: 'Ring', emoji: '💍', coins: 199 },
  ],
  // Optional: Claude writes the personal match summary when this key is set
  anthropicApiKey: process.env.ANTHROPIC_API_KEY || '',
  anthropicModel: process.env.ANTHROPIC_MODEL || 'claude-haiku-5-5',
  agoraAppId: process.env.AGORA_APP_ID || '',
  agoraAppCertificate: process.env.AGORA_APP_CERTIFICATE || '',
  // Testing only: calls work without Agora (the app shows a simulated call). Off in production,
  // and switches off by itself once the Agora keys are added (real calls).
  callsDevMode:
    process.env.NODE_ENV !== 'production' &&
    bool(process.env.CALLS_DEV_MODE, false) &&
    !(process.env.AGORA_APP_ID && process.env.AGORA_APP_CERTIFICATE),
  razorpayKeyId: process.env.RAZORPAY_KEY_ID || '',
  razorpayKeySecret: process.env.RAZORPAY_KEY_SECRET || '',
  // Testing only: payments succeed without Razorpay. Always off in production,
  // and switches off by itself once the Razorpay keys are added (real payments).
  paymentsDevMode:
    process.env.NODE_ENV !== 'production' &&
    bool(process.env.PAYMENTS_DEV_MODE, false) &&
    !(process.env.RAZORPAY_KEY_ID && process.env.RAZORPAY_KEY_SECRET),
  minAgeFemale: 18,
  minAgeMale: 18,
};

if (config.isProduction && config.jwtSecret === 'change-me-in-production') {
  throw new Error('Set JWT_SECRET in production.');
}
