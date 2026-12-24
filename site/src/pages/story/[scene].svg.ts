import { chapterSVG } from '../../story/svg';
import { things } from '../../story/things';

// The buckets beside other pages' titles.
const scenes = { head: [0, 460, 440], flight: [7, 460, 760] };

export const getStaticPaths = () => Object.entries(scenes).map(([scene, args]) => ({ params: { scene }, props: { args } }));

export const GET = async ({ props }: { props: { args: [number, number, number] } }) =>
  new Response(chapterSVG(...props.args, { things: await things(200) }), { headers: { 'Content-Type': 'image/svg+xml' } });
