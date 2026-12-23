// The sample bucket that comes with the app, rebuilt the way DemoRepository.swift builds it, so the page shows the
// same files, names and sizes. bucket.test.ts holds it to the totals the app shows.
export const kinds = ['image', 'video', 'audio', 'archive', 'document', 'other'] as const;
export type Kind = (typeof kinds)[number];

export interface Stored {
  key: string;
  bytes: number;
  kind: Kind;
  /** Billed, but in no folder: an upload that never finished, or an earlier version. */
  hidden?: 'upload' | 'version';
}

const MB = 1e6;
const GB = 1e9;

const byExtension: Record<string, Kind> = {
  jpg: 'image', arw: 'image', svg: 'image',
  mp4: 'video', mov: 'video', braw: 'video',
  wav: 'audio', zip: 'archive', md: 'document',
};
const kind = (key: string): Kind => byExtension[key.slice(key.lastIndexOf('.') + 1)] ?? 'other';

export function sampleBucket(assets: { name: string; bytes: number }[], now = new Date()): Stored[] {
  let state = 20_261_223n;
  const random = (low: number, high: number) => {
    state = BigInt.asUintN(64, state * 6_364_136_223_846_793_005n + 1_442_695_040_888_963_407n);
    return low + Number((state >> 33n) % BigInt(high - low));
  };
  const day = (days: number) => new Date(now.getTime() - days * 86_400_000).toISOString().slice(0, 10);

  const files: Stored[] = [];
  const add = (key: string, bytes: number, hidden?: Stored['hidden']) =>
    files.push({ key, bytes, kind: kind(key), ...(hidden && { hidden }) });

  const text = (value: string) => new TextEncoder().encode(value).length;
  const campaign = 'campaigns/2026-autumn/';
  for (const { name, bytes } of assets) add(campaign + name, bytes);
  add(
    `${campaign}shot-list.md`,
    text(`# Kestrel AW26: shot list\n\n${assets.map(({ name }) => `- [x] ${name.replace(/\.\w+$/, '')}\n`).join('')}`),
  );
  add(`${campaign}shot-list.md`, text('# Kestrel AW26: shot list\n\nDraft.\n'), 'version');
  add(`${campaign}aw26-selects.zip`, 486 * MB);
  const cover = assets.find(({ name }) => name.includes('lamp-night'));
  if (cover) add(`${campaign}aw26-cover-v1.jpg`, cover.bytes, 'version');

  for (const [name, size] of [['2025-autumn', 9.4], ['2026-spring', 11.9], ['2026-summer', 14.2], ['2026-autumn', 17.6]] as const) {
    for (let reel = 1; reel <= 4; reel++) add(`masters/${name}/reel-${reel}-prores.mov`, Math.trunc(size * GB) + random(0, 2 * GB));
    add(`masters/${name}/final-mix.wav`, 1_840 * MB);
    ['60s-16x9', '30s-16x9', '15s-9x16', '15s-1x1'].forEach((cut, index) =>
      add(`deliverables/${name}/kestrel-${cut}.mov`, (16_800 >> index) * MB + random(0, 300 * MB)),
    );
  }
  for (let shoot = 1; shoot <= 6; shoot++) {
    const date = day(58 + shoot * 62);
    const pad = (value: number, length: number) => String(value).padStart(length, '0');
    for (let clip = 1; clip <= 9; clip++) add(`footage/${date}/A${pad(shoot, 3)}_C${pad(clip, 3)}.braw`, random(2 * GB, 9 * GB));
    for (let frame = 1; frame <= 40; frame++) add(`photography/${date}/KS_${pad(shoot * 700 + frame, 4)}.arw`, random(41 * MB, 58 * MB));
    add(`photography/${date}/all-frames.zip`, random(11 * GB, 19 * GB));
  }
  for (let save = 0; save < 34; save++) add('projects/aw26-film.prproj', (1_900 - save * 31) * MB, save ? 'version' : undefined);
  const logo = text(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 60"><path fill="#1f4fe0" d="M10 40 60 10l50 30-50-12z"/></svg>\n',
  );
  add('brand/logo-primary.svg', logo);
  add('brand/logo-reversed.svg', logo);
  add('brand/guidelines.md', text('# Kestrel brand\n\nCobalt, coral, amber and violet.\n'));

  add('masters/2026-autumn/director-cut-prores.mov', 41 * GB, 'upload');
  add('masters/2026-summer/drone-raw-07.mov', 27 * GB, 'upload');
  add('campaigns/2026-autumn/aw26-lookbook.zip', 2_300 * MB, 'upload');
  return files;
}

export const sum = (files: { bytes: number }[]) => files.reduce((total, { bytes }) => total + bytes, 0);
