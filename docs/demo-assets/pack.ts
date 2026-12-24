// Turns what stage.py and studio.py render into the pictures the website ships: `bun docs/demo-assets/pack.ts <renders>`.
import { createRequire } from 'node:module';
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';

const site = `${import.meta.dir}/../../site`;
const sharp = createRequire(`${site}/package.json`)('sharp') as typeof import('sharp');
const [renders] = process.argv.slice(2);
const out = `${site}/src/assets/set`;
mkdirSync(`${out}/keys`, { recursive: true });

const smooth = (t: number) => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));

/** The page's grounds, from its stylesheet. */
const grounds = Object.fromEntries(
  [...readFileSync(`${site}/src/styles/global.css`, 'utf8').matchAll(/--([\w-]+): #(\w{6});/g)].map(([, name, hex]) => [name, [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16))]),
);

/**
 * A set that can stand anywhere on its ground: its paper never comes out in quite one colour, so what the edges are off by
 * is taken away, all of it at the edge and nothing in the middle. Then it fades.
 */
async function set(name: string, as: string, width: number, ground: string) {
  const { data, info } = await sharp(`${renders}/${name}.png`).resize(width).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const { width: w, height: h } = info;
  const rim = Math.round(h * 0.02);
  const wide = Math.round(h * 0.06);
  const goal = grounds[ground];
  /** What to add along one edge, softened over its length. */
  const along = (length: number, pixel: (at: number, deep: number) => number) => {
    const raw = Array.from({ length }, (_, at) => goal.map((value, c) => {
      let sum = 0;
      for (let deep = 0; deep < rim; deep++) sum += data[pixel(at, deep) * 4 + c];
      return value - sum / rim;
    }));
    return raw.map((_, at) => goal.map((_, c) => {
      const near = raw.slice(Math.max(0, at - wide), at + wide);
      return near.reduce((sum, value) => sum + value[c], 0) / near.length;
    }));
  };
  const left = along(h, (y, d) => y * w + d);
  const right = along(h, (y, d) => y * w + w - 1 - d);
  const top = along(w, (x, d) => d * w + x);
  const bottom = along(w, (x, d) => (h - 1 - d) * w + x);
  const reach = h * 0.46;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const at = (y * w + x) * 4;
      const [l, r, t, b] = [x, w - 1 - x, y, h - 1 - y].map((far) => 1 - smooth(far / reach));
      for (let c = 0; c < 3; c++) {
        const sides = l * left[y][c] + r * right[y][c];
        const ends = t * top[x][c] + b * bottom[x][c];
        // The corners belong to two edges and would count twice.
        const corners = t * (l * left[0][c] + r * right[0][c]) + b * (l * left[h - 1][c] + r * right[h - 1][c]);
        data[at + c] = Math.min(255, Math.max(0, Math.round(data[at + c] + sides + ends - corners)));
      }
      // Every column of a straight fade rounds the same way, and that shows as lines. This one has no straight parts.
      const far = Math.min(Math.min(x, w - 1 - x) / (h * 0.15), Math.min(y, h - 1 - y) / (h * 0.08));
      const drift = Math.sin(x / 31 + 3 * Math.sin(y / 83)) * Math.sin(y / 37 + 2 * Math.sin(x / 71));
      data[at + 3] = Math.round(255 * smooth(far * 1.3 - 0.15 * (1 + drift)));
    }
  await sharp(data, { raw: info }).webp({ quality: 93, alphaQuality: 90, effort: 6 }).toFile(`${out}/${as}.webp`);
}

/** Specks of one or two levels. Straight steps between two near colours show as lines; under these they don't. */
async function grain() {
  const side = 160;
  const data = Buffer.alloc(side * side * 4);
  let seed = 7;
  for (let at = 0; at < data.length; at += 4) {
    seed = (seed * 48271) % 2147483647;
    data.fill(seed & 1 ? 255 : 0, at, at + 3);
    data[at + 3] = (seed >> 3) % 4;
  }
  await sharp(data, { raw: { width: side, height: side, channels: 4 } }).png({ compressionLevel: 9 }).toFile(`${out}/grain.png`);
}

const wanted = process.argv.slice(3);
const on = (part: string) => !wanted.length || wanted.includes(part);

if (on('bucket')) await grain();
if (on('bucket')) for (const [name, ground] of [['lit', 'blue'], ['dark', 'deep'], ['empty', 'blue']]) await set(name, `bucket-${name}`, 2000, ground);
if (on('bucket')) await sharp(`${renders}/alone.png`).webp({ quality: 90, alphaQuality: 92, effort: 6 }).toFile(`${out}/bucket-alone.webp`);
if (on('pro')) {
  const price = readFileSync(`${site}/src/data/pro.ts`, 'utf8').match(/price = (\d+)/)![1];
  for (const light of ['on', 'off']) await set(`pro-${light}`, `price-${price}-${light}`, 2000, light === 'on' ? 'pro' : 'pro-off');
}

/** Cuts cut-outs to what's in them, all of them to the same frame, so that layers of one thing stay in register. */
async function trim(files: string[], width?: number) {
  const boxes = await Promise.all(files.map(async (file) => {
    const { info } = await sharp(`${renders}/${file}.png`).trim({ threshold: 2 }).toBuffer({ resolveWithObject: true });
    return { left: -info.trimOffsetLeft!, top: -info.trimOffsetTop!, right: info.width - info.trimOffsetLeft!, bottom: info.height - info.trimOffsetTop! };
  }));
  const [left, top] = [Math.min(...boxes.map((box) => box.left)), Math.min(...boxes.map((box) => box.top))];
  const frame = { left, top, width: Math.max(...boxes.map((box) => box.right)) - left, height: Math.max(...boxes.map((box) => box.bottom)) - top };
  for (const file of files)
    await sharp(`${renders}/${file}.png`).extract(frame).resize(width).webp({ quality: 90, alphaQuality: 92, effort: 6 }).toFile(`${out}/${file.split('/').at(-1)}.webp`);
}

if (on('props')) {
  const props = readdirSync(`${renders}/props`).filter((file) => file.endsWith('.png')).map((file) => `props/${file.slice(0, -4)}`);
  const layers = ['props/lock', 'props/shackle'];
  for (const prop of props.filter((prop) => !layers.includes(prop))) await trim([prop]);
  await trim(layers);
}
if (on('cost')) await trim(['cost-lid', 'cost-box']);
if (on('tipped')) await trim(['tipped'], 1500);

if (on('keys'))
  for (const file of readdirSync(`${renders}/keys`)) {
    // Cut at the sides only: every key keeps the height of the picture, and with it the common scale.
    const { info } = await sharp(`${renders}/keys/${file}`).trim({ threshold: 2 }).toBuffer({ resolveWithObject: true });
    const { width, height } = await sharp(`${renders}/keys/${file}`).metadata();
    const top = Math.round(height! * 0.14);
    await sharp(`${renders}/keys/${file}`)
      .extract({ left: Math.max(0, -info.trimOffsetLeft! - 6), width: Math.min(width!, info.width + 12), top, height: height! - top * 2 })
      .webp({ quality: 90, alphaQuality: 92 })
      .toFile(`${out}/keys/${file.replace('.png', '.webp')}`);
  }

if (on('things')) {
  // Where stage.py says each thing stands in the picture, back to front.
  const places = readFileSync(`${renders}/places.txt`, 'utf8').trim().split('\n').filter((line) => line.startsWith('PLACE')).map((line) => line.split(' ').slice(1));
  const files = readdirSync(`${renders}/things`).sort();
  const atlas = async (cells: string[], side: number, columns: number, as: string, quality: number) => {
    const input = await Promise.all(cells.map((file) => sharp(`${renders}/things/${file}`).resize(side, side).toBuffer()));
    await sharp({ create: { width: side * columns, height: side * Math.ceil(cells.length / columns), channels: 4, background: '#0000' } })
      .composite(input.map((input, i) => ({ input, left: (i % columns) * side, top: Math.floor(i / columns) * side })))
      .webp({ quality, alphaQuality: 85, effort: 6 })
      .toFile(`${out}/${as}.webp`);
  };
  const things = places.map(([name, x, y, side], rest) => {
    const frames = files.filter((file) => file.startsWith(`${name}-`) && /-\d\d\.png$/.test(file) && file.length === name.length + 7);
    return { name, x: +x, y: +y, side: +side, rest, frames };
  });
  await atlas(things.map(({ frames }) => frames[0]), 360, 7, 'things', 84);
  const turning = things.filter(({ frames }) => frames.length > 1);
  await atlas(turning.flatMap(({ frames }) => frames), 240, 16, 'things-turning', 74);
  writeFileSync(`${out}/things.json`, JSON.stringify(things.map(({ frames, ...thing }) => ({ ...thing, row: turning.findIndex(({ name }) => name === thing.name) }))) + '\n');
}

// The project's banners: the app icon as it is, the name, the line and the bucket on the page's blue.
if (on('banner')) {
  process.chdir(site);
  const { text } = await import(`${site}/src/story/card.ts`) as typeof import('../../site/src/story/card');
  const banner = async (file: string, [width, height]: number[], bucket: number[], icon: number[], name: number[], line: number[]) => {
    const [title, words] = [await text('Bucketdeck', name[0], 2000), await text('The S3 browser\nfor people who\nlive in buckets.', line[0], 2000)];
    const picture = await sharp(`${out}/bucket-lit.webp`).resize(bucket[0]).png().toBuffer();
    const top = Math.max(0, -bucket[2]);
    const [r, g, b] = grounds.blue;
    await sharp({ create: { width, height, channels: 3, background: { r, g, b } } })
      .composite([
        { input: await sharp(picture).extract({ left: 0, top, width: Math.min(bucket[0], width - bucket[1]), height: Math.min(bucket[0] - top, height) }).png().toBuffer(), left: bucket[1], top: Math.max(0, bucket[2]) },
        { input: await sharp(`${site}/../brand/app-icon/bucketdeck-1024.png`).resize(icon[0]).png().toBuffer(), left: icon[1], top: icon[2] },
        { input: title.data, left: name[1], top: name[2] },
        { input: words.data, left: line[1], top: line[2] },
      ])
      .jpeg({ quality: 93, chromaSubsampling: '4:4:4' })
      .toFile(`${site}/../brand/banner/${file}.jpg`);
  };
  // Its size; then the bucket, the icon, the name and the line, each as size, left and top.
  await banner('bucketdeck-banner', [2560, 1000], [1180, 1300, -92], [236, 150, 116], [146, 424, 158], [140, 164, 404]);
  await banner('bucketdeck-social', [1280, 640], [740, 578, -48], [132, 54, 60], [84, 206, 84], [80, 62, 236]);
}
