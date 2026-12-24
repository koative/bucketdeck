// The sample bucket with its real photos, read while building.
import { readdirSync, statSync } from 'node:fs';
import { sampleBucket, kinds } from './bucket';
import type { Row } from './canvas';

const studio = '../docs/demo-assets/studio';
const assets = readdirSync(studio)
  .filter((name) => /\.(jpg|mp4)$/.test(name))
  .sort()
  .map((name) => ({ name, bytes: statSync(`${studio}/${name}`).size }));

/** Where each photo is on disk. A film needs a frame saved in the site under its name, or the build stops. */
export const photoPaths = assets.map(({ name }) =>
  name.endsWith('.mp4') ? `src/assets/story/${name.replace('.mp4', '.jpg')}` : `${studio}/${name}`,
);
/** What each picture shows, cut out: see docs/demo-assets/README.md. */
export const thingPaths = assets.map(({ name }) => `src/assets/story/things/${name.replace(/\.\w+$/, '')}.webp`);
export const files = sampleBucket(assets);
export const photoOf = (key: string) => assets.findIndex(({ name }) => key.endsWith(`/${name}`));
export const rows: Row[] = files.map(({ key, bytes, kind, hidden }) => [key, bytes, kinds.indexOf(kind), hidden ?? null, hidden ? -1 : photoOf(key)]);
