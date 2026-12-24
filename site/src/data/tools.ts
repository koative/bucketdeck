/** The free tools, in the order every list shows them. `thing` is what stands for one on the shelf, and `height` how tall. */
export const tools = [
  { path: '/s3-cost-calculator/', name: 'S3 cost calculator', thing: 'calculator', height: 150, text: 'What your files cost a month on Amazon S3, R2, B2, Wasabi, Spaces and Hetzner.' },
  { path: '/s3-url-converter/', name: 'S3 URL converter', thing: 'signpost', height: 168, text: 'Turn an s3:// address, ARN, console link or object URL into all the others.' },
  { path: '/presigned-url-inspector/', name: 'Presigned URL inspector', thing: 'envelope', height: 98, text: 'See when a signed link expires, who signed it and what it allows.' },
  { path: '/s3-policy-generator/', name: 'S3 policy generator', thing: 'door', height: 160, text: 'Bucket and IAM policies for one bucket or folder, with nothing extra in them.' },
  { path: '/s3-cors-generator/', name: 'S3 CORS generator', thing: 'bridge', height: 92, text: 'The CORS rules a browser upload or download needs, as JSON and as a command.' },
  { path: '/s3-lifecycle-generator/', name: 'S3 lifecycle rule generator', thing: 'calendar', height: 122, text: 'Clear out unfinished uploads and old versions, and move old files to colder storage.' },
  { path: '/s3-etag-calculator/', name: 'S3 ETag calculator', thing: 'tag', height: 150, text: 'Check a local file against its S3 ETag, multipart uploads included.' },
] as const;
