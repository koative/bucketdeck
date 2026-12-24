// The share cards, drawn at build time from the same set as the pages. The build runs in site/.
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import sharp from 'sharp';
import type { pages } from '../data/pages';
import { price } from '../data/pro';
import { ground } from './palette';

type Page = (typeof pages)[number];
const [width, height] = [1200, 630];
const set = (name: string) => `src/assets/set/${name}.webp`;

/** brand/mark in white or as drawn. */
export const mark = (white: boolean) => readFile(`../brand/mark/bucketdeck-mark${white ? '-white' : ''}.svg`);

export const text = (words: string, size: number, wide: number) =>
  sharp({
    text: {
      text: `<span foreground="#fff" letter_spacing="${Math.round(size * -10)}">${words.replaceAll('&', '&amp;')}</span>`,
      font: `Funnel Display ExtraBold ${size}`, fontfile: resolve('src/assets/fonts/funnel-display-800.ttf'), width: wide, rgba: true, dpi: 72, spacing: Math.round(size * -0.12),
    },
  }).png().toBuffer({ resolveWithObject: true });

/** The part of a picture that is on the card: sharp won't place one that hangs over the edge. */
async function place(file: string, size: number, left: number, top: number) {
  const { data, info } = await sharp(file).resize(size).png().toBuffer({ resolveWithObject: true });
  const [x, y] = [Math.max(0, -left), Math.max(0, -top)];
  const area = { left: x, top: y, width: Math.min(info.width - x, width - Math.max(0, left)), height: Math.min(info.height - y, height - Math.max(0, top)) };
  return { input: await sharp(data).extract(area).png().toBuffer(), left: Math.max(0, left), top: Math.max(0, top) };
}

/** Things on the shelf, from its left end or, if there is only one, in its middle. */
async function shelf(names: string[]) {
  const [from, board] = [648, 540];
  const room = (width - from) / names.length;
  const parts = await Promise.all(names.map(async (name, index) => {
    const { data, info } = await sharp(set(name)).resize({ width: Math.round(room * 0.8), height: names.length > 1 ? 250 : 400, fit: 'inside' }).png().toBuffer({ resolveWithObject: true });
    return { input: data, left: Math.round(from + room * (index + 0.5) - info.width / 2), top: board - info.height, wide: info.width };
  }));
  const shades = parts.map(({ left, wide }) => `<ellipse cx="${left + wide / 2}" cy="${board}" rx="${wide * 0.5}" ry="9" fill="#04103a" opacity=".45" filter="url(#b)"/>`);
  const light = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}"><radialGradient id="l"><stop stop-color="#fff" stop-opacity=".22"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient><filter id="b"><feGaussianBlur stdDeviation="6"/></filter><ellipse cx="${(from + width) / 2}" cy="380" rx="420" ry="330" fill="url(#l)"/><rect x="${from}" y="${board}" width="${width}" height="26" rx="6" fill="#fff"/>${shades.join('')}</svg>`;
  return [{ input: Buffer.from(light), left: 0, top: 0 }, ...parts.map(({ input, left, top }) => ({ input, left, top }))];
}

export async function shareCard({ card, art }: Page): Promise<Uint8Array<ArrayBuffer>> {
  const pictures =
    art === 'bucket' ? [await place(set('bucket-lit'), 820, 470, -90)]
    : art === 'price' ? [await place(set(`price-${price}-on`), 740, 500, 14)]
    : await shelf(art);
  const title = await text(card, 74, 530);
  const name = await text('Bucketdeck', 34, 400);
  const png = await sharp({ create: { width, height, channels: 3, background: ground[art === 'price' ? 'pro' : art.includes('safe') ? 'deep' : 'blue'] } })
    .composite([
      ...pictures,
      { input: await sharp(await mark(true)).resize({ height: 46 }).png().toBuffer(), left: 64, top: 56 },
      { input: name.data, left: 122, top: 62 },
      { input: title.data, left: 64, top: Math.round((height - title.info.height) / 2) + 24 },
    ])
    .png()
    .toBuffer();
  return new Uint8Array(png);
}
