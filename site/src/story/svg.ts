// A chapter as a picture, for visitors without JavaScript and for the share images.
import { files, photoOf } from './files';
import { bucketPath, layouts, openingWalls, pileRadius, type Box } from './layouts';
import { hiddenColor, onBlue, onPale, chapterGround } from './palette';
import { Pile } from './pile';

const n = (value: number) => +value.toFixed(1);

export function chapterSVG(scene: number, w: number, h: number, options: { background?: string; photos?: string[] } = {}): string {
  const visible = files.flatMap((file, index) => (file.hidden ? [] : [index]));
  const photos = new Set(visible.filter((index) => photoOf(files[index].key) >= 0));
  const pile = new Pile(visible.map((file) => pileRadius(files[file], photos.has(file), w, h)), openingWalls(w, h), h * 2.4).settle();
  const boxes: Box[] = files.map(() => ({ x: 0, y: 0, w: 1, h: 1, r: 0, alpha: 0, angle: 0 }));
  visible.forEach((file, i) => (boxes[file] = pile.box(i)));
  const scenes = layouts(files, photos, w, h, boxes);
  const { boxes: placed, walls, labels } = scenes[scene];
  // The last chapter is a copy, so the originals are still in the bucket they came from.
  const drawn = scene === 7 ? [...scenes[6].boxes, ...placed] : placed;
  const pale = chapterGround[scene] === 'pale';
  const colors = pale ? onPale : onBlue;

  const bands = walls.map(
    (wall) =>
      `<path d="${bucketPath(wall)}" fill="url(#glass)"/><path d="${bucketPath(wall, wall.band / 2)}" fill="none" stroke="#fff" stroke-opacity=".36" stroke-width="${n(wall.band)}"/>` +
      `<path d="${bucketPath(wall, wall.band)}" fill="none" stroke="#fff" stroke-opacity=".85" stroke-width="${n(Math.max(1, wall.band * 0.12))}"/>`,
  );
  const tiles = drawn.flatMap((box, place) => {
    const index = place % files.length;
    if (box.alpha === 0) return [];
    const at = `x="${n(box.x - box.w / 2)}" y="${n(box.y - box.h / 2)}" width="${n(box.w)}" height="${n(box.h)}"`;
    const turn = Math.abs(box.angle) > 0.001 ? ` transform="rotate(${n((box.angle * 180) / Math.PI)} ${n(box.x)} ${n(box.y)})"` : '';
    const file = files[index];
    const photo = options.photos?.[photoOf(file.key)];
    if (photo && !file.hidden && box.w > 9 && box.h > 9) {
      return [
        `<clipPath id="p${index}"><rect ${at} rx="${n(box.r)}"/></clipPath><g${turn}><image href="${photo}" ${at} preserveAspectRatio="xMidYMid slice" clip-path="url(#p${index})"/></g>`,
      ];
    }
    return file.hidden
      ? [`<rect ${at} rx="${n(box.r)}" fill="${hiddenColor}" fill-opacity=".15" stroke="${hiddenColor}" stroke-width="1.5" stroke-dasharray="5 4"/>`]
      : [`<rect ${at} rx="${n(box.r)}" fill="${colors[file.kind]}"${turn}/>`];
  });
  const names = labels.map(({ x, y, title, detail, align, size, tag }) => {
    // The tag's width is a guess here: there is no canvas to measure the name with.
    const wide = title.length * size * 0.56 + size * 1.4;
    const plate = tag ? `<path d="M${n(x)},${n(y)}h${n(wide)}v${n(size * 1.1)}q0,${n(size * 0.8)} ${n(-size * 0.8)},${n(size * 0.8)}h${n(size * 1.6 - wide)}q${n(-size * 0.8)},0 ${n(-size * 0.8)},${n(-size * 0.8)}z" fill="#08215a"/>` : '';
    return (
      `${plate}<g fill="#fff" text-anchor="${align === 'center' ? 'middle' : 'start'}" font-family="Funnel Display, system-ui, sans-serif"><text x="${n(tag ? x + size * 0.7 : x)}" y="${n(y + size * (tag ? 1.24 : 0.6))}" font-weight="800" font-size="${size}">${title}</text>` +
      (detail ? `<text x="${n(x)}" y="${n(y + size * 1.7)}" font-size="${n(Math.max(10, size * 0.72))}">${detail}</text>` : '') +
      '</g>'
    );
  });
  const ground = options.background ? `<rect width="${w}" height="${h}" fill="${options.background}"/>` : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}"><linearGradient id="glass" x2="0" y2="1"><stop offset=".5" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity=".3"/></linearGradient>${ground}${bands.join('')}${tiles.join('')}${names.join('')}</svg>`;
}
