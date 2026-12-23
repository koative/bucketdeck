import { providers } from './providers';
import { tools } from './tools';

interface Page {
  path: string;
  name: string;
  /** The line on its share card. */
  card: string;
  art: 'icon' | 'pile' | 'sizes';
  text: string;
}

const cards: Record<(typeof tools)[number]['path'], [string, Page['art']]> = {
  '/s3-cost-calculator/': ['What does your bucket cost?', 'sizes'],
  '/s3-url-converter/': ['One S3 address, written every way.', 'pile'],
  '/presigned-url-inspector/': ['When does this link stop working?', 'pile'],
  '/s3-policy-generator/': ['A key for one bucket. Nothing else.', 'pile'],
  '/s3-cors-generator/': ['CORS rules that match the first time.', 'pile'],
  '/s3-lifecycle-generator/': ['A bucket that tidies up after itself.', 'sizes'],
  '/s3-etag-calculator/': ['Is it the same file?', 'pile'],
};

/** Every page search engines should know: the sitemap, the share cards and llms.txt come from this list. */
export const pages: Page[] = [
  { path: '/', name: 'Bucketdeck', card: 'See into your buckets.', art: 'icon', text: 'What the app does, how it treats your keys, and which services it was tested with.' },
  { path: '/pro/', name: 'Bucketdeck Pro', card: 'For when buckets are part of the job.', art: 'sizes', text: 'Cost Insights, Quick Share, copies between services and scheduled backups. One payment.' },
  { path: '/tools/', name: 'Free S3 tools', card: 'Small tools for S3’s sharp edges.', art: 'pile', text: 'All the tools in one list.' },
  ...tools.map(({ path, name, text }): Page => ({ path, name, text, card: cards[path][0], art: cards[path][1] })),
  ...providers.map(({ slug, name, description }): Page => ({ path: `/${slug}/`, name: `Bucketdeck for ${name}`, text: description, card: `${name}, on your Mac.`, art: 'pile' })),
  { path: '/changelog/', name: 'Changelog', card: 'What’s new in Bucketdeck.', art: 'icon', text: 'What changed in each version.' },
  { path: '/support/', name: 'Support', card: 'Stuck? Start here.', art: 'icon', text: 'How to reach us, and what to check when a connection fails.' },
  { path: '/privacy/', name: 'Privacy', card: 'Your keys and files stay yours.', art: 'icon', text: 'What the app and this site do, and don’t, with your data.' },
  { path: '/terms/', name: 'Pro terms', card: 'One payment. Plain terms.', art: 'icon', text: 'What a Pro license includes, and refunds.' },
];
