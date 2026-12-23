import sharp from 'sharp';
import { pages } from '../data/pages';
import { mark, shareCard } from '../story/card';
import { ground } from '../story/palette';

const clear = { r: 0, g: 0, b: 0, alpha: 0 };
const images: Record<string, () => Promise<Uint8Array>> = {
  favicon: async () => sharp(await mark(false)).resize(96, 96, { fit: 'contain', background: clear }).png().toBuffer(),
  // iOS rounds the corners itself.
  'touch-icon': async () =>
    sharp({ create: { width: 180, height: 180, channels: 3, background: ground.blue } })
      .composite([{ input: await sharp(await mark(true)).resize({ height: 124 }).png().toBuffer() }])
      .png()
      .toBuffer(),
  // Old links to the first share card.
  og: () => shareCard(pages[0]),
};

export const getStaticPaths = () => Object.keys(images).map((image) => ({ params: { image } }));
export const GET = async ({ params }: { params: { image: string } }) =>
  new Response(new Uint8Array(await images[params.image]()), { headers: { 'Content-Type': 'image/png' } });
