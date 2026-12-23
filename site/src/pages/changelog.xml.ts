import { site } from '../data/links';
import { releaseNotes } from '../data/notes';

const escape = (text: string) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

export async function GET() {
  const items = (await releaseNotes()).filter(({ date }) => date).map(({ version, html, date }) => {
    const link = new URL(`/changelog/#${version}`, site).href;
    return `<item><title>Bucketdeck ${version.slice(1)}</title><link>${link}</link><guid>${link}</guid><pubDate>${new Date(date!).toUTCString()}</pubDate><description>${escape(html)}</description></item>`;
  });
  return new Response(
    `<?xml version="1.0" encoding="UTF-8"?>\n<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom"><channel><title>Bucketdeck changelog</title><link>${site}changelog/</link><atom:link href="${site}changelog.xml" rel="self" type="application/rss+xml"/><description>What changed in each version of Bucketdeck, the native S3 browser for Mac.</description><language>en</language>\n${items.join('\n')}\n</channel></rss>\n`,
    { headers: { 'Content-Type': 'application/rss+xml' } },
  );
}
