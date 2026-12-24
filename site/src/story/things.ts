// The campaign's things as data for pictures that can't load files of their own.
import sharp from 'sharp';
import { thingPaths } from './files';

const made = new Map<string, Promise<string[]>>();

export const things = (side: number, as: 'webp' | 'png' = 'webp') => {
  const key = `${side}${as}`;
  if (!made.has(key)) {
    made.set(key, Promise.all(thingPaths.map(async (path) => `data:image/${as};base64,${(await sharp(path).resize(side).toFormat(as, { quality: 76 }).toBuffer()).toString('base64')}`)));
  }
  return made.get(key)!;
};
