import sharp from 'sharp';
import { HttpError } from './http.js';

// Limits for member photos. Normal phone photos pass easily; tiny, blurry or blank images don't.
export const MIN_SIDE_PX = 400; // shortest side
export const MIN_SHARPNESS = 10; // edge strength (Laplacian variance at 512 px)
export const MIN_CONTRAST = 12; // brightness spread; blank or single-colour images are below this

const LAPLACIAN = { width: 3, height: 3, kernel: [0, 1, 0, 1, -4, 1, 0, 1, 0], offset: 128 };

/** Measures a picture: size, sharpness and contrast. */
export async function measurePhoto(buffer) {
  const img = sharp(buffer, { failOn: 'error' }).rotate();
  const meta = await img.metadata();
  const grey = img.clone().greyscale().resize(512, 512, { fit: 'inside' });
  const [stats, edges] = await Promise.all([grey.clone().stats(), grey.clone().convolve(LAPLACIAN).raw().toBuffer()]);
  let sum = 0;
  let sq = 0;
  for (const v of edges) {
    sum += v;
    sq += v * v;
  }
  const mean = sum / edges.length;
  // EXIF rotation can swap width and height; the shortest side is what matters
  const w = meta.width ?? 0;
  const h = meta.height ?? 0;
  return { shortSide: Math.min(w, h), sharpness: sq / edges.length - mean * mean, contrast: stats.channels[0].stdev };
}

/** Throws a friendly 400 if the photo is too small, blurry or blank. */
export async function assertClearPhoto(buffer) {
  let m;
  try {
    m = await measurePhoto(buffer);
  } catch {
    throw new HttpError(400, "This photo can't be opened. Please choose another one.");
  }
  if (m.shortSide < MIN_SIDE_PX) {
    throw new HttpError(400, 'This photo is too small. Please use a clear photo at least 400 pixels wide.');
  }
  if (m.contrast < MIN_CONTRAST) {
    throw new HttpError(400, 'This photo looks blank. Please upload a clear photo of yourself.');
  }
  if (m.sharpness < MIN_SHARPNESS) {
    throw new HttpError(400, 'This photo is blurry. Please upload a sharp, clear photo of yourself.');
  }
  return m;
}
