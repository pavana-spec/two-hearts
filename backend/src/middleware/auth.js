import jwt from 'jsonwebtoken';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, asyncHandler } from '../lib/http.js';

export function signToken(user) {
  return jwt.sign({ sub: user.id, role: user.role }, config.jwtSecret, { expiresIn: config.jwtExpiresIn });
}

/** Requires a valid app token. Blocked users are rejected. */
export const requireAuth = asyncHandler(async (req, _res, next) => {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) throw new HttpError(401, 'Login required');
  let payload;
  try {
    payload = jwt.verify(token, config.jwtSecret);
  } catch {
    throw new HttpError(401, 'Session expired, please log in again');
  }
  const user = await prisma.user.findUnique({ where: { id: payload.sub } });
  if (!user) throw new HttpError(401, 'Account not found');
  if (user.status === 'BLOCKED') throw new HttpError(403, 'Your account has been blocked');
  req.user = user;
  next();
});

export function requireAdmin(req, _res, next) {
  if (req.user?.role !== 'ADMIN') return next(new HttpError(403, 'Admins only'));
  next();
}

/** Only approved users with a profile can browse and send interests. */
export function requireApprovedProfile(req, _res, next) {
  if (req.user.role === 'ADMIN') return next();
  if (req.user.status !== 'APPROVED') {
    return next(new HttpError(403, 'Your profile is waiting for approval'));
  }
  next();
}
