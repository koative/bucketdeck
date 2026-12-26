import { alternatives } from './alternatives';
import { providers } from './providers';
import { tools } from './tools';

interface Page {
  path: string;
  name: string;
  /** The line on its share card. */
  card: string;
  /** The set on it, or the things on its shelf. */
  art: 'bucket' | 'price' | string[];
  text: string;
}

const cards: Record<(typeof tools)[number]['path'], string> = {
  '/s3-cost-calculator/': 'What does your bucket cost?',
  '/s3-url-converter/': 'One S3 address, written every way.',
  '/presigned-url-inspector/': 'When does this link stop working?',
  '/s3-policy-generator/': 'A key for one bucket. Nothing else.',
  '/s3-cors-generator/': 'CORS rules that match the first time.',
  '/s3-lifecycle-generator/': 'A bucket that tidies up after itself.',
  '/s3-etag-calculator/': 'Is it the same file?',
};

/** Every page search engines should know: the sitemap, the share cards and llms.txt come from this list. */
export const pages: Page[] = [
  { path: '/', name: 'Bucketdeck', card: 'See into your buckets.', art: 'bucket', text: 'What the app does, how it treats your keys, and which services it was tested with.' },
  { path: '/pro/', name: 'Bucketdeck Pro', card: 'For when buckets are part of the job.', art: 'price', text: 'Cost Insights, Quick Share, copies between services and scheduled backups. One payment.' },
  { path: '/tools/', name: 'Free S3 tools', card: 'Small tools for S3’s sharp edges.', art: ['calculator', 'signpost', 'tag'], text: 'All the tools in one list.' },
  ...tools.map(({ path, name, text, thing }): Page => ({ path, name, text, card: cards[path], art: [thing] })),
  ...providers.map(({ slug, name, description }): Page => ({ path: `/${slug}/`, name: `Bucketdeck for ${name}`, text: description, card: `${name}, on your Mac.`, art: ['plug'] })),
  { path: '/cyberduck-alternative/', name: 'A Cyberduck alternative', card: 'For files that live in buckets.', art: ['scales'], text: 'When Cyberduck is the better choice, and when Bucketdeck is.' },
  ...alternatives.map(({ slug, name, description }): Page => ({ path: `/${slug}/`, name: `Bucketdeck or ${name}`, text: description, card: `Bucketdeck or ${name}?`, art: ['scales'] })),
  { path: '/changelog/', name: 'Changelog', card: 'What’s new in Bucketdeck.', art: ['parcels'], text: 'What changed in each version.' },
  { path: '/support/', name: 'Support', card: 'Stuck? Start here.', art: ['telephone'], text: 'How to reach us, and what to check when a connection fails.' },
  { path: '/privacy/', name: 'Privacy', card: 'Your keys and files stay yours.', art: ['safe'], text: 'What the app and this site do, and don’t, with your data.' },
  { path: '/terms/', name: 'Pro terms', card: 'One payment. Plain terms.', art: ['pen'], text: 'What a Pro license includes, and refunds.' },
];
