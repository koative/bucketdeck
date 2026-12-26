import { docs, repo, site } from '../data/links';
import { pages } from '../data/pages';
import { price, trialDays } from '../data/pro';

const list = (paths: typeof pages) => paths.map(({ path, name, text }) => `- [${name}](${new URL(path, site).href}): ${text}`).join('\n');

export const GET = () => {
  const about = pages.filter(({ path }) => ['/', '/pro/', '/changelog/', '/privacy/', '/terms/'].includes(path));
  const apps = pages.filter(({ name }) => name.startsWith('Bucketdeck for '));
  const comparisons = pages.filter(({ name }) => name.startsWith('Bucketdeck or '));
  const tools = pages.filter((page) => ![about, apps, comparisons].some((group) => group.includes(page)));
  return new Response(`# Bucketdeck

> A free, open-source, native S3 browser for Mac. It opens Amazon S3, Cloudflare R2, Backblaze B2, MinIO and other S3-compatible storage, stays read-only until you allow changes, and keeps keys in the macOS Keychain.

Bucketdeck needs macOS 26 or later and is licensed under GPL-3.0, except for Bucketdeck Pro, whose code isn’t public. Pro is $${price} once, with a ${trialDays}-day trial. The app talks directly to the storage service; there is no server in between. It is not affiliated with Amazon or any other storage service.

## App
${list(about)}

## Services
${list(apps)}

## Comparisons
${list(comparisons)}

## Free tools
They run in the browser and send nothing anywhere.
${list(tools)}

## Source and docs
- [Source code](${repo})
- [Compatibility tests](${docs}/compatibility.md)
- [Security](${docs}/security.md)
`, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
};
