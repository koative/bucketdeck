import { pages } from '../../data/pages';
import { shareCard } from '../../story/card';

type Page = (typeof pages)[number];
export const getStaticPaths = () => pages.map((page) => ({ params: { name: page.path.replaceAll('/', '') || 'home' }, props: { page } }));
export const GET = async ({ props }: { props: { page: Page } }) => new Response(await shareCard(props.page), { headers: { 'Content-Type': 'image/png' } });
