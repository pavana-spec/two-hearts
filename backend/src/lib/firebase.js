import admin from 'firebase-admin';
import { config } from '../config.js';

let initialized = false;

function init() {
  if (initialized) return;
  const options = {};
  if (config.firebaseServiceAccount) {
    options.credential = admin.credential.cert(JSON.parse(config.firebaseServiceAccount));
  } else {
    // Uses GOOGLE_APPLICATION_CREDENTIALS or the default credentials on Google Cloud.
    options.credential = admin.credential.applicationDefault();
  }
  if (config.firebaseProjectId) options.projectId = config.firebaseProjectId;
  admin.initializeApp(options);
  initialized = true;
}

/**
 * Checks the Firebase ID token the app gets after OTP verification and
 * returns { uid, phone }.
 */
export async function verifyFirebaseIdToken(idToken) {
  if (config.devAuthBypass && idToken.startsWith('dev:')) {
    const phone = idToken.slice(4);
    if (!/^\+\d{10,15}$/.test(phone)) throw new Error('Invalid dev phone');
    return { uid: `dev-${phone}`, phone };
  }
  init();
  const decoded = await admin.auth().verifyIdToken(idToken, true);
  if (!decoded.phone_number) throw new Error('Token has no phone number');
  return { uid: decoded.uid, phone: decoded.phone_number };
}
