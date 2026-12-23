import sharp from 'sharp';
import { photoPaths } from '../../story/files';

export const getStaticPaths = () => photoPaths.map((path, index) => ({ params: { index: String(index) }, props: { path } }));

export async function GET({ props }: { props: { path: string } }) {
  const image = await sharp(props.path).resize({ width: 560, height: 560, fit: 'outside' }).webp({ quality: 74 }).toBuffer();
  return new Response(new Uint8Array(image), { headers: { 'Content-Type': 'image/webp' } });
}
