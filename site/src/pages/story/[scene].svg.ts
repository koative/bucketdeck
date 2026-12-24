import { chapterSVG } from '../../story/svg';
import { things } from '../../story/things';

// The chapters worth a picture where scripts don't run, and the bucket beside other pages' titles.
const scenes = { bucket: [0, 1200, 760], folders: [2, 1200, 760], sizes: [4, 1200, 760], hidden: [5, 1200, 760], copy: [7, 1200, 760], head: [0, 460, 440], flight: [7, 460, 760] };

export const getStaticPaths = () => Object.entries(scenes).map(([scene, args]) => ({ params: { scene }, props: { args } }));

export const GET = async ({ props }: { props: { args: [number, number, number] } }) =>
  new Response(chapterSVG(...props.args, { things: await things(200) }), { headers: { 'Content-Type': 'image/svg+xml' } });
