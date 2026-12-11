// Vibe matching: how well two members fit, from their interests and their
// answers to a few quick "vibe" questions. The score is calculated here
// (instant and free). If ANTHROPIC_API_KEY is set, Claude also writes a short
// personal summary of why the two might click; otherwise a summary is built
// from the shared answers.
import { config } from '../config.js';
import { ageFrom } from './http.js';

export const INTERESTS = [
  'Music', 'Movies', 'Travel', 'Cooking', 'Foodie', 'Fitness', 'Yoga', 'Reading',
  'Dancing', 'Singing', 'Photography', 'Art', 'Gaming', 'Cricket', 'Football',
  'Trekking', 'Nature', 'Pets', 'Fashion', 'Shopping', 'Tech', 'Startups',
  'Spirituality', 'Volunteering', 'Writing', 'Bikes & cars', 'Coffee', 'Board games',
];

/**
 * Questions with their answers. `ordered: true` means neighbouring answers are close.
 * group: 'vibe' (personality) or 'lifestyle' (shown on the profile and usable as partner preferences).
 * required: false for questions added later, so older app versions can still save a profile.
 */
export const VIBE_QUESTIONS = [
  { id: 'lookingFor', question: 'What are you looking for?', weight: 3,
    options: ['Marriage', 'Serious relationship', 'Friendship first', 'Still figuring it out'] },
  { id: 'weekend', question: 'Your perfect weekend', weight: 2,
    options: ['Party with friends', 'Movie & chill at home', 'Travel & adventure', 'Family time'] },
  { id: 'personality', question: 'You are more of an…', weight: 2, ordered: true,
    options: ['Introvert', 'Ambivert', 'Extrovert'] },
  { id: 'talk', question: 'Best way to connect', weight: 2,
    options: ['Long calls', 'Texting all day', 'Meeting in person', 'Video calls'] },
  { id: 'loveLanguage', question: 'Your love language', weight: 2,
    options: ['Quality time', 'Kind words', 'Gifts', 'Helping out', 'Hugs & touch'] },
  { id: 'sleep', question: 'Early bird or night owl?', weight: 1,
    options: ['Early bird', 'Night owl', 'Depends on the day'] },
  { id: 'bodyType', question: 'Your body type', group: 'lifestyle', weight: 0, required: false,
    options: ['Slim', 'Fit / athletic', 'Average', 'Chubby / curvy'] },
  { id: 'style', question: 'Your style', group: 'lifestyle', weight: 1, required: false,
    options: ['Posh & classy', 'Traditional', 'Modern & trendy', 'Simple & casual'] },
  { id: 'food', question: 'Food habits', group: 'lifestyle', weight: 1.5,
    options: ['Vegetarian', 'Eggetarian', 'Non-vegetarian', 'Vegan'] },
  { id: 'drinks', question: 'Do you drink?', group: 'lifestyle', weight: 1, ordered: true,
    options: ['Never', 'Socially', 'Regularly'] },
  { id: 'smoking', question: 'Do you smoke?', group: 'lifestyle', weight: 1, ordered: true, required: false,
    options: ['Never', 'Sometimes', 'Regularly'] },
  { id: 'partying', question: 'How often do you party?', group: 'lifestyle', weight: 1, ordered: true, required: false,
    options: ['Rarely', 'Sometimes', 'Every weekend'] },
];

/** "Your ideal partner": pick any answers you like for each (nothing picked = any). */
export const PARTNER_QUESTIONS = [
  { id: 'bodyType', question: 'Body type' },
  { id: 'style', question: 'Style' },
  { id: 'partying', question: 'Party vibe' },
  { id: 'drinks', question: 'Drinking' },
  { id: 'smoking', question: 'Smoking' },
  { id: 'food', question: 'Food habits' },
].map((p) => ({ ...p, options: VIBE_QUESTIONS.find((q) => q.id === p.id).options }));

/** Lifestyle answers others can see on a profile. */
export function lifestyleOf(vibe) {
  if (!vibe) return {};
  return Object.fromEntries(
    VIBE_QUESTIONS.filter((q) => q.group === 'lifestyle' && vibe[q.id]).map((q) => [q.id, vibe[q.id]]),
  );
}

/**
 * How well someone fits a member's partner preferences, 0..1, or null when
 * the member set no preferences (or the other person has not answered them).
 */
export function typeFit(prefs, vibe) {
  if (!prefs || !vibe) return null;
  let asked = 0;
  let ok = 0;
  for (const p of PARTNER_QUESTIONS) {
    const want = prefs[p.id];
    if (!Array.isArray(want) || !want.length || !vibe[p.id]) continue;
    asked += 1;
    if (want.includes(vibe[p.id])) ok += 1;
  }
  return asked ? ok / asked : null;
}

/** True when someone matches every preference the member set. */
export function fitsType(prefs, vibe) {
  return typeFit(prefs, vibe) === 1;
}

/** Short phrases used when both members gave the same answer. */
const SAME = {
  lookingFor: (a) => `Both looking for: ${a.toLowerCase()}`,
  weekend: (a) => `Same perfect weekend: ${a.toLowerCase()}`,
  personality: (a) => `Both ${a.toLowerCase()}s`,
  talk: (a) => `Both prefer ${a.toLowerCase()}`,
  loveLanguage: (a) => `Same love language: ${a.toLowerCase()}`,
  sleep: (a) => (a === 'Depends on the day' ? 'Flexible sleep times' : `Both ${a.toLowerCase()}s`),
  food: (a) => `Both ${a.toLowerCase()}`,
  drinks: (a) => (a === 'Never' ? 'Neither of you drinks' : `Both drink ${a.toLowerCase()}`),
  style: (a) => `Same style: ${a.toLowerCase()}`,
  smoking: (a) => (a === 'Never' ? 'Neither of you smokes' : `Both smoke ${a.toLowerCase()}`),
  partying: (a) => (a === 'Every weekend' ? 'Both love to party' : `Both party ${a.toLowerCase()}`),
};

const FOOD_CLOSE = { 'Vegetarian|Vegan': 0.7, 'Vegetarian|Eggetarian': 0.7, 'Eggetarian|Non-vegetarian': 0.6 };

function answerScore(q, a, b) {
  if (a === b) return 1;
  if (q.ordered) {
    const gap = Math.abs(q.options.indexOf(a) - q.options.indexOf(b));
    return gap === 1 ? 0.5 : 0;
  }
  if (q.id === 'food') return FOOD_CLOSE[`${a}|${b}`] ?? FOOD_CLOSE[`${b}|${a}`] ?? 0.2;
  if (q.id === 'lookingFor') {
    const serious = ['Marriage', 'Serious relationship'];
    if (serious.includes(a) && serious.includes(b)) return 0.7;
  }
  if (q.id === 'sleep' && (a === 'Depends on the day' || b === 'Depends on the day')) return 0.6;
  return 0.15;
}

/** True when a profile has filled in enough to be matched. */
export function canMatch(profile) {
  return Boolean(profile && (profile.interests?.length || 0) >= 3 && profile.vibe && Object.keys(profile.vibe).length);
}

/**
 * Match two profiles. Returns { percent, sharedInterests, highlights, differences }.
 * Weights: vibe answers 50%, interests 40%, age gap 5%, same city 5%.
 */
export function computeMatch(a, b) {
  const ia = new Set(a.interests || []);
  const shared = (b.interests || []).filter((x) => ia.has(x));
  const smaller = Math.min(ia.size, (b.interests || []).length) || 1;
  // Sharing 60% of the smaller list already counts as a full interest match.
  const interestScore = Math.min(1, shared.length / (smaller * 0.6));

  let vSum = 0;
  let vMax = 0;
  const highlights = [];
  const differences = [];
  for (const q of VIBE_QUESTIONS) {
    const x = a.vibe?.[q.id];
    const y = b.vibe?.[q.id];
    if (!x || !y || !q.weight) continue;
    vMax += q.weight;
    const s = answerScore(q, x, y);
    vSum += s * q.weight;
    if (s === 1) highlights.push(SAME[q.id](x));
    else if (s < 0.5 && q.weight >= 2) differences.push(`${q.question.replace(/\?|…/g, '')}: ${x} vs ${y}`);
  }
  const vibeScore = vMax ? vSum / vMax : 0.5;

  const gap = Math.abs(ageFrom(a.dateOfBirth) - ageFrom(b.dateOfBirth));
  const ageScore = gap <= 3 ? 1 : gap <= 6 ? 0.7 : gap <= 10 ? 0.4 : 0.1;
  const cityScore = a.city && b.city && a.city.trim().toLowerCase() === b.city.trim().toLowerCase() ? 1 : 0.4;

  let raw = 0.5 * vibeScore + 0.4 * interestScore + 0.05 * ageScore + 0.05 * cityScore;
  // Partner preferences ("my type") count for 20% when either member set them
  const mine = typeFit(a.partnerPrefs, b.vibe);
  const theirs = typeFit(b.partnerPrefs, a.vibe);
  const fits = [mine, theirs].filter((f) => f !== null);
  if (fits.length) raw = 0.8 * raw + 0.2 * (fits.reduce((s, f) => s + f, 0) / fits.length);
  if (mine === 1) highlights.unshift('Just your type');
  if (mine === 1 && theirs === 1) highlights[0] = 'You are each other\'s type';
  const percent = Math.max(1, Math.min(99, Math.round(raw * 100)));
  if (cityScore === 1) highlights.push(`Both in ${b.city}`);
  return { percent, sharedInterests: shared, highlights, differences };
}

export function matchLabel(percent) {
  if (percent >= 85) return 'Amazing match';
  if (percent >= 70) return 'Great match';
  if (percent >= 55) return 'Good match';
  if (percent >= 40) return 'Some things in common';
  return 'Opposites attract?';
}

/** Coins a member pays to see a vibe match (0 = free). */
export function matchPriceFor(gender) {
  return gender === 'FEMALE' ? config.matchPriceFemale : config.matchPriceMale;
}

function ruleSummary(result, other) {
  const name = other.fullName.split(' ')[0];
  const parts = [];
  if (result.sharedInterests.length) parts.push(`you both enjoy ${result.sharedInterests.slice(0, 3).join(', ').toLowerCase()}`);
  if (result.highlights.length) parts.push(result.highlights[0].charAt(0).toLowerCase() + result.highlights[0].slice(1));
  const start = parts.length ? `You and ${name} have a lot to talk about: ${parts.join(', and ')}.` : `You and ${name} are quite different, which can make for great conversations.`;
  const tip = result.sharedInterests[0]
    ? ` Try starting with ${result.sharedInterests[0].toLowerCase()}.`
    : ' Ask about their perfect weekend.';
  return start + tip;
}

/**
 * A 2–3 sentence summary of why two people might click. Uses Claude when
 * ANTHROPIC_API_KEY is set (falls back to the rule-based text on any error).
 */
export async function matchSummary(result, me, other) {
  if (!config.anthropicApiKey) return ruleSummary(result, other);
  const describe = (p) => ({
    firstName: p.fullName.split(' ')[0], age: ageFrom(p.dateOfBirth), city: p.city, occupation: p.occupation,
    interests: p.interests, vibe: p.vibe, about: p.about || undefined,
  });
  const prompt = `Two members of a dating app. Write 2-3 warm, specific sentences (under 70 words) to the first person, explaining why they and the second person might click, and suggest one conversation starter. Mention one honest difference kindly if there is one. Do not mention caste, religion or money. Match score: ${result.percent}%.

First person (the reader): ${JSON.stringify(describe(me))}
Second person: ${JSON.stringify(describe(other))}`;
  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-api-key': config.anthropicApiKey, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify({ model: config.anthropicModel, max_tokens: 200, messages: [{ role: 'user', content: prompt }] }),
      signal: AbortSignal.timeout(12000),
    });
    if (!r.ok) throw new Error(`Claude API ${r.status}`);
    const j = await r.json();
    const text = j.content?.find((c) => c.type === 'text')?.text?.trim();
    return text || ruleSummary(result, other);
  } catch (e) {
    console.warn('AI match summary failed, using rule-based text:', e.message);
    return ruleSummary(result, other);
  }
}
