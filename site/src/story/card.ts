// The share cards, drawn at build time from the same tiles as the pages.
import { readFile } from 'node:fs/promises';
import sharp from 'sharp';
import type { pages } from '../data/pages';
import { ground } from './palette';
import { chapterSVG } from './svg';
import { things } from './things';

type Page = (typeof pages)[number];
const [width, height] = [1200, 630];
const photo = (name: string) => `../docs/demo-assets/studio/aw26-${name}.jpg`;

/** brand/mark in white or as drawn. The build runs in site/. */
export const mark = (white: boolean) => readFile(`../brand/mark/bucketdeck-mark${white ? '-white' : ''}.svg`);

/** The app icon's fan of photos, rising from its bucket. */
async function icon(): Promise<string> {
  const cards = [['arches', -17], ['vases', 17], ['headphones', 0]] as const;
  const images = await Promise.all(cards.map(async ([name, turn], index) => {
    const data = (await sharp(photo(name)).resize(330, 560, { fit: 'cover' }).jpeg({ quality: 88 }).toBuffer()).toString('base64');
    return `<clipPath id="c${index}"><rect x="347" y="134" width="330" height="560" rx="62"/></clipPath><g transform="rotate(${turn} 512 900)"><image href="data:image/jpeg;base64,${data}" x="347" y="134" width="330" height="560" clip-path="url(#c${index})"/></g>`;
  }));
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="120 90 784 830" width="560" height="593"><linearGradient id="b" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="#cfe0ff"/></linearGradient>${images.join('')}<path d="M204 520q0-46 46-46h524q46 0 46 46v64a308 308 0 0 1-616 0Z" fill="url(#b)"/></svg>`;
}

const text = (words: string, size: number, wide: number) =>
  sharp({
    text: {
      text: `<span foreground="#fff" letter_spacing="${Math.round(size * -18)}">${words.replaceAll('&', '&amp;')}</span>`,
      font: `Funnel Display ExtraBold ${size}`, fontfile: 'src/assets/fonts/funnel-display-800.ttf', width: wide, rgba: true, dpi: 72, spacing: Math.round(size * -0.12),
    },
  }).png().toBuffer({ resolveWithObject: true });

const draw = {
  icon: async () => ({ input: Buffer.from(await icon()), left: 620, top: 24 }),
  pile: async () => ({ input: await sharp(Buffer.from(chapterSVG(0, 520, 560, { things: await things(320, 'png') }))).png().toBuffer(), left: 650, top: 0 }),
  // The scene leaves its upper half to the words on the page; the card wants the map alone.
  sizes: async () => ({ input: await sharp(Buffer.from(chapterSVG(5, 560, 1500, { background: ground.pale }))).extract({ left: 0, top: 870, width: 560, height: 630 }).png().toBuffer(), left: 640, top: 0 }),
};
// Settling the pile takes a second, and most cards share it.
const drawn: Partial<Record<Page['art'], ReturnType<(typeof draw)[Page['art']]>>> = {};

export async function shareCard({ card, art }: Page): Promise<Uint8Array<ArrayBuffer>> {
  const picture = await (drawn[art] ??= draw[art]());
  const title = await text(card, 78, 540);
  const name = await text('Bucketdeck', 34, 400);
  const top = Math.round((height - title.info.height) / 2) + 24;
  const png = await sharp({ create: { width, height, channels: 3, background: ground.blue } })
    .composite([
      picture,
      { input: await sharp(await mark(true)).resize({ height: 46 }).png().toBuffer(), left: 64, top: 56 },
      { input: name.data, left: 122, top: 62 },
      { input: title.data, left: 64, top },
    ])
    .png()
    .toBuffer();
  return new Uint8Array(png);
}
