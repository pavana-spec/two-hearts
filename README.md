# Kalyanam – dating app (website + Android + iOS)

Members sign up with their mobile number and an OTP, fill in their details, search
by occupation, send interests, and once connected talk through paid in-app voice and
video calls or pay to see each other's phone number. An admin approves every new profile.

```
matrimony/
├── backend/    Node.js + Express + PostgreSQL API (Prisma)
├── app/        Flutter app – one codebase for Android, iOS and the website
└── docker-compose.yml   runs the database + API on a server
```

## What it does

| Area | Features |
|---|---|
| Sign up / login | Mobile number → OTP by SMS (Firebase Phone Auth). Same flow for new and returning users. |
| Profile | Full name, gender, date of birth, caste, sub-caste, occupation, education, city, state, height, **family description**, about me, profile photo. Minimum age 18. |
| Home page | **Search by occupation** (type or tap a chip), plus filters for caste, city, brides/grooms and age range. Members see the opposite gender by default. |
| Interests | Send an interest with a short message; the other person accepts or declines. |
| Phone numbers (paid) | Numbers are **never** shown just because an interest is accepted. After acceptance, a member taps **View phone number** and pays ₹199 (men and women; both prices set in `.env`). Payment is by Razorpay (UPI, cards, wallets). Each number is paid for once. |
| Coins | Men buy coin packs (100 = ₹99, 300 = ₹249, 1000 = ₹699 by default) by Razorpay. The balance shows at the top of the home page. |
| Calls (paid) | Connected members can make in-app **voice** and **video** calls (Agora). Men pay per started minute – 10 coins voice, 20 coins video. Women call free. All call money is yours. The call ends by itself when the man's coins run out; the other person can decline, and an unanswered call rings for 45 seconds. |
| Vibe match (paid) | Every member picks 3–10 interests and answers 8 quick vibe questions (what they're looking for, perfect weekend, personality, love language, food, sleep, drinking, how they like to talk). The app works out a **match %** between a man and each woman (and the other way round, the same number) – vibe answers 50%, shared interests 40%, age gap and city 10%. Men pay **20 coins** once per profile to see it; women see it free (`MATCH_PRICE_COINS_*`). The result shows shared interests, what you have in common, key differences and a short "why you'd click" summary – written by Claude if `ANTHROPIC_API_KEY` is set, otherwise built from the answers. Vibe answers stay private; others only see the result. |
| Admin panel | Counts of waiting / approved / blocked members, number-unlock and coin earnings, calls and call minutes; approve or block profiles. New profiles stay hidden until approved. Admins are set by phone number. |

## 1. Run it on your computer (test mode, no Firebase needed)

You need: **Node.js 20+**, **PostgreSQL 14+** and **Flutter 3.27+**.

```bash
# Database
createdb matrimony            # or create it in pgAdmin

# Backend
cd backend
cp .env.example .env          # set DATABASE_URL; for testing set DEV_AUTH_BYPASS, PAYMENTS_DEV_MODE, CALLS_DEV_MODE=true
npm install
npx prisma migrate deploy     # creates the tables
npm run db:seed               # optional: 6 sample profiles
npm run dev                   # API on http://localhost:4000

# App (another terminal)
cd app
flutter pub get
flutter run -d chrome --dart-define=DEV_AUTH=true --dart-define=API_BASE_URL=http://localhost:4000
```

In test mode no SMS is sent: enter any number and any 6 digits.
Log in with the number in `ADMIN_PHONES` (default `9999999999`) to see the Admin tab.
On an Android emulator use `API_BASE_URL=http://10.0.2.2:4000`.

In test mode payments are a "Test payment" button and calls connect without real audio/video.

Backend tests: `npm test` (needs `DEV_AUTH_BYPASS=true` and a test database).

### Test APK on your Android phone

`Kalyanam-test.apk` is a **test build**: no real SMS (any 6 digits work), and it talks to the backend
running on your computer over Wi-Fi.

1. Run the backend as above with `DEV_AUTH_BYPASS=true`, `PAYMENTS_DEV_MODE=true`, `CALLS_DEV_MODE=true`.
2. Find your computer's Wi-Fi address (Windows: `ipconfig`, Mac/Linux: `ip addr`), e.g. `192.168.1.5`.
   Allow port 4000 through the computer's firewall. Phone and computer must be on the same Wi-Fi.
3. Install the APK on the phone (allow "Install unknown apps"), open it, tap **Server:** under the
   Send OTP button and enter `http://192.168.1.5:4000` (your address).

Build it yourself:
```bash
flutter build apk --release -P cleartext=true --dart-define=DEV_AUTH=true --dart-define=API_BASE_URL=http://192.168.1.5:4000
```
For the real app, leave out `-P cleartext=true` and `DEV_AUTH`, and use your `https://` server address.

## 2. Turn on real OTP (Firebase Phone Auth)

1. Create a project at https://console.firebase.google.com → **Authentication → Sign-in method → Phone → Enable**.
2. Connect the app (writes `lib/firebase_options.dart` and the Android/iOS config files):
   ```bash
   cd app
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
3. **Android:** in Firebase project settings, add your app's **SHA-1 and SHA-256** fingerprints
   (`cd android && ./gradlew signingReport`). Phone Auth will not work without them.
4. **iOS:** enable Push Notifications + Background Modes (remote notifications) in Xcode, upload your
   APNs key in Firebase, and add the `REVERSED_CLIENT_ID` URL scheme from `GoogleService-Info.plist`.
5. **Website:** add your domain under **Authentication → Settings → Authorized domains**.
6. **Backend:** Firebase → Project settings → Service accounts → **Generate new private key**.
   Put the JSON on one line in `FIREBASE_SERVICE_ACCOUNT`, set `FIREBASE_PROJECT_ID`, and set
   `DEV_AUTH_BYPASS=false`.
7. Build the app **without** `DEV_AUTH=true`.

Firebase's free plan includes a limited number of SMS a day; for more, switch the project to the
Blaze (pay-as-you-go) plan.

## 3. Turn on payments (Razorpay)

1. Sign up at https://razorpay.com and complete KYC (needs a bank account and business details).
2. Dashboard → **Account & Settings → API Keys** → generate keys. Start with **Test mode** keys.
3. In `backend/.env` set `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `PUBLIC_BASE_URL=https://api.yourdomain.com`
   and `PAYMENTS_DEV_MODE=false`. Set prices with `CONTACT_PRICE_MALE_INR` / `CONTACT_PRICE_FEMALE_INR`.
4. How it works: the app asks the API for a Razorpay payment link, opens it, the member pays, Razorpay
   sends them to `/api/payments/razorpay/callback` (the signature is checked), and the number unlocks.
   The app also re-checks the payment status when the member taps "I've paid".
5. Switch to Live keys once test payments work. Earnings show in the Admin tab and in your Razorpay dashboard.

For local testing, `PAYMENTS_DEV_MODE=true` shows a "Test payment" button instead of Razorpay.

## 4. Turn on calls (Agora)

1. Sign up at https://console.agora.io and create a project with **Secured mode: APP ID + Token**.
2. Copy the **App ID** and **Primary Certificate** into `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE`,
   and set `CALLS_DEV_MODE=false`. The first 10,000 minutes each month are free; after that Agora bills per minute.
3. Rates and coin packs are set with `CALL_RATE_*` and `COIN_PACKS` in `.env`.
4. Real calls work in the **Android and iOS apps**. On the website the call buttons work in test mode only.
5. Incoming calls show while the app is open (it checks every few seconds). To ring a phone when the
   app is closed, add push notifications (Firebase Cloud Messaging) later.

## 5. Go live

**Backend (any Linux server / VPS):**
```bash
cp backend/.env.example backend/.env   # fill in JWT_SECRET, ADMIN_PHONES, Firebase, PUBLIC_BASE_URL
docker compose up -d                    # PostgreSQL + API on port 4000
```
Put it behind HTTPS (e.g. Nginx + Let's Encrypt, or Caddy) as `https://api.yourdomain.com`.
Photos are stored in the `uploads` volume; back up it and the database.

**Website:**
```bash
cd app
flutter build web --release --dart-define=API_BASE_URL=https://api.yourdomain.com
```
Upload `app/build/web/` to any static host (Firebase Hosting, Netlify, Vercel, or the same server).

**Android app (Play Store):**
```bash
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com
```
Change the app id `com.matrimony.matrimony_app` first (in `android/app/build.gradle`) and set up
release signing.

**iOS app (App Store):** `flutter build ipa --release --dart-define=API_BASE_URL=...` on a Mac with Xcode.

## API

| Method | Path | Purpose |
|---|---|---|
| POST | `/api/auth/firebase` `{idToken}` | Log in / sign up with the Firebase OTP token → app token |
| GET | `/api/me` | My account and profile |
| PUT | `/api/me/profile` | Create or update my profile |
| POST | `/api/me/photo` | Upload photo (multipart field `photo`, JPG/PNG/WebP, max 5 MB) |
| GET | `/api/profiles?occupation=&caste=&city=&gender=&minAge=&maxAge=&page=` | Search |
| GET | `/api/profiles/occupations` | Occupations for the quick-search chips |
| GET | `/api/profiles/:userId` | One profile (+ interest status) |
| POST / GET / PATCH | `/api/interests` | Send, list (`?type=received|sent`), accept/decline |
| GET | `/api/admin/stats`, `/api/admin/users?status=` | Admin dashboard |
| PATCH | `/api/admin/users/:id/status` | Approve / block |
| POST | `/api/payments/contact/:userId` | Start unlocking a phone number (free, or returns a Razorpay link) |
| GET | `/api/payments/:id` | Payment status |
| GET | `/api/payments/razorpay/callback` | Razorpay redirect after payment (signature checked) |
| GET / POST | `/api/wallet`, `/api/wallet/buy` `{packId}` | Coin balance, packs and rates; buy a pack |
| POST | `/api/calls` `{calleeId, type}` | Start a VOICE or VIDEO call (402 not enough coins, 403 not connected, 409 busy) |
| GET | `/api/calls/incoming`, `/api/calls/history`, `/api/calls/:id` | Ringing call, past calls, call status |
| POST | `/api/calls/:id/accept`, `/decline`, `/end` | Answer, decline, hang up (coins charged on end) |

## Before launch

- Add a Privacy Policy and Terms page (the login screen links to them) – you collect phone numbers,
  dates of birth, caste and photos, so India's DPDP Act applies.
- Add a "Report profile" option and a way for members to delete their account.
- Dating apps with paid calls need strong safety: block/report during calls, and screen for fake profiles.
- Google Play and the App Store may require their own in-app billing for digital goods like coins.
  Check their payment policies before publishing; Razorpay works freely on the website.
- Consider photo moderation and push notifications for calls later.
