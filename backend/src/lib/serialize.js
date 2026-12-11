import { config } from '../config.js';
import { ageFrom } from './http.js';
import { blurredPath } from './safety.js';
import { lifestyleOf } from './match.js';

export function photoUrl(req, path) {
  if (!path) return null;
  if (/^https?:\/\//.test(path)) return path;
  const base = config.publicBaseUrl || `${req.protocol}://${req.get('host')}`;
  return `${base}${path}`;
}

/** Profile as other members see it. The phone number is only included when allowed. */
export function publicProfile(req, user, { includePhone = false, includeVibe = false, revealPhotos = false, self = false } = {}) {
  const p = user.profile;
  if (!p) return null;
  // Photo privacy: until we match, others see only a blurred profile picture and no gallery
  const own = self || req.user?.id === user.id;
  const blurred = p.photosPrivate && !own && !revealPhotos && req.user?.role !== 'ADMIN';
  return {
    userId: user.id,
    fullName: p.fullName,
    gender: p.gender,
    age: ageFrom(p.dateOfBirth),
    dateOfBirth: p.dateOfBirth.toISOString().slice(0, 10),
    caste: p.caste,
    subCaste: p.subCaste,
    occupation: p.occupation,
    education: p.education,
    city: p.city,
    state: p.state,
    heightCm: p.heightCm,
    familyDescription: p.familyDescription,
    about: p.about,
    photoUrl: blurred ? photoUrl(req, blurredPath(p.photoUrl)) : photoUrl(req, p.photoUrl),
    photos: blurred ? [] : (p.photos || []).map((u) => photoUrl(req, u)),
    photosBlurred: blurred,
    ...(own ? { photosPrivate: p.photosPrivate } : {}),
    verified: Boolean(user.verifiedAt),
    // Company email confirmed: others see only the company domain, never the address
    workVerified: user.workEmailVerifiedAt && user.workEmail ? user.workEmail.split('@')[1] : null,
    interests: p.interests || [],
    // Lifestyle (body type, style, food, drinking, smoking, partying) is shown on the profile
    lifestyle: lifestyleOf(p.vibe),
    // Your own ideal-partner choices are private to you
    ...(own ? { partnerPrefs: p.partnerPrefs || {} } : {}),
    // Vibe answers are private: only the owner sees them (others see the match result)
    ...(includeVibe ? { vibe: p.vibe || null } : {}),
    ...(includePhone ? { phone: user.phone } : {}),
  };
}

/** The signed-in user's own account. */
export function me(req, user) {
  return {
    id: user.id,
    phone: user.phone,
    email: user.email ?? null,
    workEmail: user.workEmailVerifiedAt ? user.workEmail : null,
    role: user.role,
    status: user.status,
    coinBalance: user.coinBalance,
    verified: Boolean(user.verifiedAt),
    rewardPoints: user.rewardPoints ?? 0,
    premiumUntil: user.premiumUntil && user.premiumUntil.getTime() > Date.now() ? user.premiumUntil : null,
    profileComplete: Boolean(user.profile),
    profile: user.profile ? publicProfile(req, user, { includeVibe: true, self: true }) : null,
  };
}
