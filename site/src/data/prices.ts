// Read from the app's own price tables, so the site and the app can't disagree.
import amazon from '../../../Packages/Bucketdeck/Sources/BucketdeckCore/AmazonPrices.swift?raw';
import others from '../../../Packages/Bucketdeck/Sources/BucketdeckCore/StoragePricing.swift?raw';
import type { Service } from './monthly';

const binary = 1_073_741_824;

function standard(service: string): number {
  // R2's entry has two prices; the site shows the one in force on the day it is built.
  const entry = others.match(new RegExp(`case \\.${service}:[\\s\\S]*?"STANDARD": Rate\\(storage: ([^,]+),`))?.[1];
  const raise = entry?.match(/^raised \? ([\d.]+) : ([\d.]+)$/);
  const price = Number(raise ? raise[Date.now() >= Date.UTC(2027, 2, 15) ? 1 : 2] : entry);
  if (!(price > 0)) throw new Error(`No price for ${service} in StoragePricing.swift`);
  return price;
}

export const amazonChecked = amazon.match(/published = "([\d-]+)"/)?.[1] ?? '';
export const othersChecked = others.match(/"USD", "([\d-]+)"/)?.[1] ?? '';

/** Region → USD per GB and month in S3 Standard, first 50 TB. */
export const amazonRegions: Record<string, number> = Object.fromEntries(
  [...amazon.matchAll(/"([a-z]+(?:-[a-z]+)+-\d)": \[\s*"STANDARD": \(([\d.]+),/g)].map((m) => [m[1], Number(m[2])]),
);
if (Object.keys(amazonRegions).length < 20) throw new Error('AmazonPrices.swift could not be read');

/** Amazon first; its price follows the region chosen on the page. */
export const services: Service[] = [
  { id: 'amazon', name: 'Amazon S3 Standard', currency: 'USD', perGB: amazonRegions['us-east-1'], gigabyte: binary },
  { id: 'r2', name: 'Cloudflare R2', currency: 'USD', perGB: standard('cloudflareR2'), gigabyte: 1e9, free: 10, note: 'Goes up to $0.0185 per GB by March 15, 2027.' },
  { id: 'b2', name: 'Backblaze B2', currency: 'USD', perGB: standard('backblazeB2'), gigabyte: 1e9, free: 10 },
  { id: 'wasabi', name: 'Wasabi', currency: 'USD', perGB: standard('wasabi'), gigabyte: binary, base: 1024 * standard('wasabi'), included: 1024, note: 'Bills at least 1 TB, and deleted files until they are 90 days old.' },
  { id: 'spaces', name: 'DigitalOcean Spaces', currency: 'USD', perGB: standard('digitalOceanSpaces'), gigabyte: binary, base: 5, included: 250, note: '$5 a month includes 250 GB.' },
  { id: 'hetzner', name: 'Hetzner', currency: 'EUR', perGB: standard('hetzner'), gigabyte: 1e9, base: 6.49, included: 1000, note: '€6.49 a month includes 1 TB. Before VAT.' },
];
