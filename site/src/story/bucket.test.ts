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

import { layouts, treemap } from './layouts';

test('a treemap covers its area without leaving it', () => {
  const area = { x: 10, y: 20, w: 300, h: 200 };
  const values = [50, 30, 12, 5, 2, 1];
  const rects = treemap(values, area);
  rects.forEach(({ x, y, w, h }, i) => {
    expect(w * h).toBeCloseTo((values[i] / 100) * 60_000, 3);
    expect(x >= 10 - 1e-6 && y >= 20 - 1e-6 && x + w <= 310 + 1e-6 && y + h <= 220 + 1e-6).toBe(true);
  });
});

test.each([[1280, 860], [375, 812], [1920, 1080], [768, 1024]])('every chapter places every file at %d×%d', (w, h) => {
  const photos = files.flatMap((file, i) => (!file.hidden && /aw26-[^/]+\.(jpg|mp4)$/.test(file.key) ? [i] : []));
  const scenes = layouts(files, new Set(photos), w, h);
  expect(scenes).toHaveLength(8);
  for (const scene of scenes) {
    expect(scene.boxes).toHaveLength(files.length);
    expect(scene.boxes.every((box) => [box.x, box.y, box.w, box.h].every(Number.isFinite) && box.w > 0 && box.h > 0)).toBe(true);
  }
  // Every picture has its thing in the opening and on both sides of the copy, inside the page and clear of the words.
  for (const at of [0, 6, 7]) expect(scenes[at].boxes.flatMap((box, i) => (box.thing ? [i] : []))).toEqual(photos);
  for (const i of photos) {
    const { x, y, w: side } = scenes[0].boxes[i];
    expect([x - side / 2 > 0, x + side / 2 < w, y - side / 2 > h * 0.56]).toEqual([true, true, true]);
  }
  // The tallest folder has to fit under the page's header, and under the text on phones.
  expect(Math.min(...scenes[2].walls.map(({ top }) => top))).toBeGreaterThan(w < 735 ? h * 0.36 : 84);
});
