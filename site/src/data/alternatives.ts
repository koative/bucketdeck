import { price } from './pro';

// Facts about the other apps read on their own sites on December 26, 2026. Where a site doesn't mention a feature, the page says nothing about it.
export interface Alternative {
  slug: string;
  name: string;
  description: string;
  lede: string;
  /** What is compared, Bucketdeck, the other app. */
  rows: [string, string, string][];
  /** Reasons to keep or pick the other app. */
  theirs: string[];
  /** Reasons to pick Bucketdeck. */
  ours: string[];
  faq: { q: string; a: string }[];
  sources: { name: string; url: string }[];
}

export const checked = 'December 26, 2026';

const cost = `Free. Pro is optional, $${price} once`;
const needs = 'macOS 26 or later';
const opens = 'Amazon S3 and S3-compatible storage';
const license = 'GPL-3.0, except Pro';

export const alternatives: Alternative[] = [
  {
    slug: 'cyberduck-alternative',
    name: 'Cyberduck',
    description: 'Bucketdeck and Cyberduck side by side for S3 on a Mac: price, license, macOS versions, expiring links and old versions, and when Cyberduck is the better pick.',
    lede: 'Both are free and open source. Cyberduck connects to almost anything. Bucketdeck does S3 and nothing else.',
    rows: [
      ['Price', cost, 'Free. A donation turns off the donation prompt'],
      ['License', license, 'GPL-3.0'],
      ['Runs on', needs, 'macOS 10.13 or later, and Windows'],
      ['Connects to', opens, 'FTP, SFTP, WebDAV, SMB, S3, Backblaze B2, Azure, Google Drive, Dropbox and more'],
      ['Previews', 'Thumbnails in the grid, and Quick Look', 'Quick Look'],
      ['Links that expire', '15 minutes to 7 days, with a QR code', 'An hour, a day, a week or a month'],
      ['Old versions', 'Lists deleted files, shows a folder as it was on a date, restores', 'Lists the versions of a file and reverts to one'],
    ],
    theirs: [
      'You also use FTP, SFTP, WebDAV or a cloud drive.',
      'Your Mac runs something older than macOS 26, or you need the same app on Windows.',
      'You sign in to AWS with the browser or an OpenID Connect provider.',
    ],
    ours: [
      'Your buckets hold pictures and video, and you want to see them before you open them.',
      'You want a connection that can’t change anything until you allow it.',
      'You want to know which folders fill the bucket.',
    ],
    faq: [
      { q: 'Can I use both?', a: 'Yes. Both talk to the same bucket directly, and neither keeps anything in it for itself. The same access key works in both.' },
      { q: 'Does Bucketdeck import Cyberduck bookmarks?', a: 'No. Add the connection again with its endpoint, region and keys. Bucketdeck can also use a named profile from the AWS CLI.' },
      { q: 'Can Bucketdeck do SFTP?', a: 'No, and it isn’t planned. Keep Cyberduck for that.' },
    ],
    sources: [
      { name: 'Cyberduck downloads', url: 'https://cyberduck.io/download/' },
      { name: 'Cyberduck’s S3 documentation', url: 'https://docs.cyberduck.io/protocols/s3/' },
    ],
  },
  {
    slug: 'transmit-alternative',
    name: 'Transmit',
    description: 'Bucketdeck and Transmit 5 compared for S3 on a Mac: what each costs, which macOS it needs, what it connects to, and when Transmit is worth its price.',
    lede: 'Transmit is a file transfer app for many kinds of servers. Bucketdeck is free and only does S3.',
    rows: [
      ['Price', cost, '$45 plus tax, after a 7-day trial'],
      ['Source code', license, 'Closed'],
      ['Runs on', needs, 'macOS 13 or later'],
      ['Connects to', opens, 'FTP, SFTP, WebDAV, S3, Backblaze B2, Google Drive, Dropbox, Azure and more'],
      ['Keeping folders the same', 'Compares, then copies what’s new or changed. Never deletes', 'File Sync between local and remote folders, in any combination'],
    ],
    theirs: [
      'You publish to web servers over SFTP or FTP.',
      'You want to sync one server with another.',
      'Your Mac runs macOS 13, 14 or 15.',
    ],
    ours: [
      'Everything you keep is in S3, R2, MinIO or another S3-compatible store.',
      'You want to read the code of the app that holds your keys.',
      'You need to bring back a file that was deleted from a versioned bucket.',
    ],
    faq: [
      { q: 'Is Bucketdeck really free?', a: `Yes. Browsing, previews, uploads, share links, versions and Storage Overview are free, with no limits and no account. Pro is a separate one-time purchase of $${price}.` },
      { q: 'Can Bucketdeck mount a bucket in the Finder?', a: 'No. You drag files between its window and the Finder instead.' },
      { q: 'Is there something for unfinished uploads?', a: 'Cost Insights in Bucketdeck Pro finds them and shows what they cost. Our free lifecycle rule generator writes the rule that clears them, whichever app you use.' },
    ],
    sources: [
      { name: 'Transmit 5', url: 'https://panic.com/transmit/' },
      { name: 'Amazon S3 in Transmit 5', url: 'https://help.panic.com/transmit/transmit5/s3/' },
    ],
  },
  {
    slug: 'forklift-alternative',
    name: 'ForkLift',
    description: 'Bucketdeck and ForkLift 4 compared for S3 on a Mac: price and updates, macOS versions, two panes or one bucket, and which one suits your files.',
    lede: 'ForkLift can stand in for the Finder and connects to servers on the side. Bucketdeck stays with your buckets.',
    rows: [
      ['Price', cost, '$19.95 for one person, with a year of updates'],
      ['Source code', license, 'Closed'],
      ['Runs on', needs, 'macOS 14.6 or later'],
      ['Connects to', opens, 'SFTP, FTP, WebDAV, S3, Backblaze B2, Google Drive, OneDrive, Dropbox, SMB, AFP and NFS'],
      ['Layout', 'One pane as a grid or a list, with an Info panel', 'Two panes, side by side'],
      ['Keeping folders the same', 'Compares, then copies what’s new or changed. Never deletes', 'Sync in one or both directions'],
    ],
    theirs: [
      'You want one app for the files on your Mac and on your servers.',
      'You like working in two panes.',
      'You need a sync that goes both ways.',
    ],
    ours: [
      'You want metadata, tags, storage classes and versions in view, not only names and sizes.',
      'You send links that expire on their own.',
      'You’d rather not pay for updates.',
    ],
    faq: [
      { q: 'Do I lose ForkLift when its year of updates ends?', a: 'No. BinaryNights says you can keep the last version your license covers for as long as you like.' },
      { q: 'Does Bucketdeck have two panes?', a: 'No. To move files inside a bucket, drag them onto a folder in the sidebar or the path bar. Copies between two storage services are part of Pro.' },
      { q: 'Can Bucketdeck browse the files on my Mac?', a: 'Only to compare a local folder with one in the bucket. For everything else there is the Finder, or ForkLift.' },
    ],
    sources: [
      { name: 'ForkLift 4', url: 'https://binarynights.com/' },
      { name: 'ForkLift licenses', url: 'https://binarynights.com/store' },
    ],
  },
];
