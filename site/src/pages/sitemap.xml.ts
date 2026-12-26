import { site } from '../data/links';
import { pages } from '../data/pages';

const written = Object.keys(import.meta.glob('./*.astro'))
  .map((file) => file.slice(2, -6))
  .filter((name) => !['404', 'sample-link', 'thanks', '[alternative]', '[provider]'].includes(name))
  .map((name) => (name === 'index' ? '/' : `/${name}/`));

export function GET() {
  const missing = written.filter((path) => !pages.some((page) => page.path === path));
  if (missing.length) throw new Error(`Add ${missing.join(', ')} to src/data/pages.ts`);
  const urls = pages.map(({ path }) => `  <url><loc>${new URL(path, site).href}</loc></url>`).join('\n');
  return new Response(`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`, {
    headers: { 'Content-Type': 'application/xml' },
  });
}
