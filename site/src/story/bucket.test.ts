import { expect, test } from 'bun:test';
import { readdirSync, statSync } from 'node:fs';
import { sampleBucket, sum } from './bucket';

const studio = `${import.meta.dir}/../../../docs/demo-assets/studio`;
const assets = readdirSync(studio).filter((name) => !name.startsWith('.')).sort().map((name) => ({ name, bytes: statSync(`${studio}/${name}`).size }));
const files = sampleBucket(assets);

test('the page’s bucket holds what the app shows for the sample bucket', () => {
  const visible = files.filter((file) => !file.hidden);
  expect(visible).toHaveLength(342 + assets.length);
  // Without the campaign's pictures: those are read from disk, by the app too.
  expect(((sum(visible) - sum(assets)) / 1e9).toFixed(2)).toBe('616.68');
  const folder = (name: string) => (sum(visible.filter(({ key }) => key.startsWith(`${name}/`))) / 1e9).toFixed(2);
  expect(['masters', 'footage', 'deliverables', 'photography'].map(folder)).toEqual(['232.62', '168.81', '128.53', '84.34']);
  expect((sum(files.filter(({ hidden }) => hidden === 'upload')) / 1e9).toFixed(1)).toBe('70.3');
  const versions = files.filter(({ hidden }) => hidden === 'version');
  expect(versions).toHaveLength(35);
  expect((sum(versions) / 1e9).toFixed(2)).toBe('45.31');
});
