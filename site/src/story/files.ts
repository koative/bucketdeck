// The sample bucket with its real photos, read while building.
import { readdirSync, statSync } from 'node:fs';
import { sampleBucket } from './bucket';

const studio = '../docs/demo-assets/studio';
const assets = readdirSync(studio)
  .filter((name) => /\.(jpg|mp4)$/.test(name))
  .sort()
  .map((name) => ({ name, bytes: statSync(`${studio}/${name}`).size }));

/** What each picture shows, cut out: see docs/demo-assets/README.md. */
export const thingPaths = assets.map(({ name }) => `src/assets/story/things/${name.replace(/\.\w+$/, '')}.webp`);
export const files = sampleBucket(assets);
export const photoOf = (key: string) => assets.findIndex(({ name }) => key.endsWith(`/${name}`));
