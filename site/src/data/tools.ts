/** The free tools, in the order every list shows them. */
export const tools = [
  { path: '/s3-cost-calculator/', name: 'S3 cost calculator', text: 'What your files cost a month on Amazon S3, R2, B2, Wasabi, Spaces and Hetzner.' },
  { path: '/s3-url-converter/', name: 'S3 URL converter', text: 'Turn an s3:// address, ARN, console link or object URL into all the others.' },
  { path: '/presigned-url-inspector/', name: 'Presigned URL inspector', text: 'See when a signed link expires, who signed it and what it allows.' },
  { path: '/s3-policy-generator/', name: 'S3 policy generator', text: 'Bucket and IAM policies for one bucket or folder, with nothing extra in them.' },
  { path: '/s3-cors-generator/', name: 'S3 CORS generator', text: 'The CORS rules a browser upload or download needs, as JSON and as a command.' },
  { path: '/s3-lifecycle-generator/', name: 'S3 lifecycle rule generator', text: 'Clear out unfinished uploads and old versions, and move old files to colder storage.' },
  { path: '/s3-etag-calculator/', name: 'S3 ETag calculator', text: 'Check a local file against its S3 ETag, multipart uploads included.' },
] as const;
