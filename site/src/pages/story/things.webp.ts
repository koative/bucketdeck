import sharp from 'sharp';
import { thingPaths } from '../../story/files';

const side = 460;

/** What the campaign's pictures show, cut out and side by side. */
export async function GET() {
  const cells = await Promise.all(thingPaths.map((path) => sharp(path).resize(side, side).toBuffer()));
  const image = await sharp({ create: { width: side * cells.length, height: side, channels: 4, background: '#0000' } })
    .composite(cells.map((input, index) => ({ input, left: index * side, top: 0 })))
    .webp({ quality: 80, alphaQuality: 90 })
    .toBuffer();
  return new Response(new Uint8Array(image), { headers: { 'Content-Type': 'image/webp' } });
}
