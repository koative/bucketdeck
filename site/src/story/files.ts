// The sample bucket with its real photos, read while building.
import { readdirSync, statSync } from 'node:fs';
import { sampleBucket } from './bucket';

const studio = '../docs/demo-assets/studio';
const assets = readdirSync(studio)
  .filter((name) => /\.(jpg|mp4)$/.test(name))
  .sort()
  .map((name) => ({ name, bytes: statSync(`${studio}/${name}`).size }));

export const files = sampleBucket(assets);
