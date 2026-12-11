export class HttpError extends Error {
  constructor(status, message, details) {
    super(message);
    this.status = status;
    this.details = details;
  }
}

/** Wraps async route handlers so thrown errors reach the error middleware. */
export const asyncHandler = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

export function ageFrom(dateOfBirth, now = new Date()) {
  const dob = new Date(dateOfBirth);
  let age = now.getUTCFullYear() - dob.getUTCFullYear();
  const m = now.getUTCMonth() - dob.getUTCMonth();
  if (m < 0 || (m === 0 && now.getUTCDate() < dob.getUTCDate())) age -= 1;
  return age;
}

/** Date of birth bounds (inclusive) for an age range. */
export function dobRangeForAges(minAge, maxAge, now = new Date()) {
  const y = now.getUTCFullYear();
  const m = now.getUTCMonth();
  const d = now.getUTCDate();
  const range = {};
  if (minAge !== undefined) range.lte = new Date(Date.UTC(y - minAge, m, d));
  if (maxAge !== undefined) range.gt = new Date(Date.UTC(y - maxAge - 1, m, d));
  return range;
}
