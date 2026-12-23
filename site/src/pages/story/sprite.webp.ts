import sharp from 'sharp';
import { photoPaths } from '../../story/files';

const side = 144;

/** The bucket's photos side by side, for tiles too small to need a file each. */
export async function GET() {
  const tiles = await Promise.all(photoPaths.map((path) => sharp(path).resize(side, side).toBuffer()));
  const image = await sharp({ create: { width: side * tiles.length, height: side, channels: 3, background: '#08215a' } })
    .composite(tiles.map((input, index) => ({ input, left: index * side, top: 0 })))
    .webp({ quality: 76 })
    .toBuffer();
  return new Response(new Uint8Array(image), { headers: { 'Content-Type': 'image/webp' } });
}
