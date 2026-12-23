// Facts read in each service's own documentation on December 23, 2026, and in docs/compatibility.md.
export interface Provider {
  slug: string;
  name: string;
  /** In the middle of a sentence. */
  short: string;
  heading: string;
  lede: string;
  description: string;
  endpoint: string;
  region: string;
  /** What the compatibility tests say. */
  tested: { ok: boolean; text: string };
  /** A line break starts a command. */
  keys: { steps: string[]; note: string; page: string };
  setup: string;
  notes: { title: string; text: string }[];
  faq: { q: string; a: string }[];
  /** In prices.ts, for a monthly price. */
  price?: string;
}

export const checked = 'December 23, 2026';

export const providers: Provider[] = [
  {
    slug: 'cloudflare-r2-mac',
    name: 'Cloudflare R2',
    short: 'R2',
    heading: 'Cloudflare R2, as an app on your Mac.',
    lede: 'Browse R2 buckets with thumbnails, drag files in and out, and send links that expire. Bucketdeck is free and tested against R2.',
    description: 'A native, free Mac app for Cloudflare R2: which endpoint and region to use, how to make a token for one bucket, and what R2 leaves out of the S3 API.',
    endpoint: 'https://ACCOUNT_ID.r2.cloudflarestorage.com',
    region: 'auto',
    tested: { ok: true, text: 'Browsing and the full write round trip pass live tests, with an API token limited to one bucket.' },
    keys: {
      steps: [
        'In the Cloudflare dashboard, open R2 and choose Manage API tokens.',
        'Create an Account API token. Object Read only is enough to browse and download; Object Read & Write also uploads and deletes.',
        'Limit it to the buckets you need, then copy the Access Key ID and the Secret Access Key.',
      ],
      note: 'The secret is shown once. If you make tokens through Cloudflare’s API instead, the secret is the SHA-256 hash of the token’s value, not the value itself.',
      page: 'https://developers.cloudflare.com/r2/api/tokens/',
    },
    setup: 'Choose Cloudflare R2 and enter your account ID. The endpoint and the region fill in. A token limited to certain buckets can’t list the others, so enter the bucket’s name as well.',
    notes: [
      { title: 'Buckets in the EU have another endpoint', text: 'A bucket created under the EU jurisdiction only answers at ACCOUNT_ID.eu.r2.cloudflarestorage.com, and a FedRAMP one at ACCOUNT_ID.fedramp.r2.cloudflarestorage.com. Type that endpoint in place of the one that was filled in.' },
      { title: 'A deleted file is gone', text: 'R2 has no versioning in its S3 API. Bucketdeck tells you so before it deletes, and Show Deleted Files has nothing to show here.' },
      { title: 'No tags either', text: 'R2 doesn’t implement object tagging. Content types and your own metadata work, and Bucketdeck edits both.' },
      { title: 'Links that expire use the long address', text: 'Presigned links work for up to 7 days, on the r2.cloudflarestorage.com address only. A custom domain can serve public files, but not signed ones.' },
      { title: 'Downloads are free, storage isn’t', text: 'Cloudflare doesn’t charge for traffic to the internet. It removes unfinished uploads after 7 days by default, so they rarely add up.' },
    ],
    faq: [
      { q: 'What region do I use for R2?', a: 'auto. If a program insists on an AWS name, us-east-1 means the same thing to R2.' },
      { q: 'Where do I find my R2 account ID?', a: 'It’s the first part of the S3 API address that the R2 page in the Cloudflare dashboard shows, 32 letters and digits.' },
      { q: 'Can I move a bucket from Amazon S3 to R2 with Bucketdeck?', a: 'Yes, with Bucketdeck Pro. It copies between any two connections through your Mac, keeps content types and metadata, and continues where it stopped. Tags don’t come along, because R2 has none.' },
    ],
    price: 'r2',
  },
  {
    slug: 'backblaze-b2-mac',
    name: 'Backblaze B2',
    short: 'B2',
    heading: 'A Mac app for Backblaze B2 buckets.',
    lede: 'Open B2 through its S3-compatible API: thumbnails, Quick Look, links that expire, and the old versions B2 keeps without telling you.',
    description: 'Use Backblaze B2 on a Mac with a free native app: the S3 endpoint and region, which application key works, and why old versions of files keep costing you.',
    endpoint: 'https://s3.REGION.backblazeb2.com',
    region: 'The part after s3. in your bucket’s endpoint, such as us-west-004',
    tested: { ok: false, text: 'The endpoint is built in, but we haven’t run our live tests against B2 yet. Your keys stay read-only until you allow changes.' },
    keys: {
      steps: [
        'In the B2 console, open Application Keys and choose Add a New Application Key.',
        'Pick the bucket and Read Only or Read and Write. Turn on Allow List All Bucket Names if you want to see every bucket.',
        'Use the keyID as the access key and the applicationKey as the secret.',
      ],
      note: 'The applicationKey is shown once. For the S3-compatible API, Backblaze tells you to use a standard key like this one, not your master key.',
      page: 'https://www.backblaze.com/docs/cloud-storage-create-and-manage-app-keys',
    },
    setup: 'Choose Backblaze B2 and enter the region from your bucket’s endpoint. If the key is for one bucket, enter the bucket’s name too.',
    notes: [
      { title: 'Every bucket keeps every version', text: 'B2 buckets are versioned from the start. Replace a file and the old one is hidden, not removed, and stays on the bill until a lifecycle rule or you delete it. The default setting keeps all versions.' },
      { title: 'Deleting hides', text: 'Delete a file by its name and earlier versions stay in the bucket. That’s good news on a bad day: they can be brought back.' },
      { title: 'Tags aren’t kept', text: 'B2 answers tag requests with an empty list and refuses uploads that carry tags. File info and content types work.' },
      { title: 'HTTPS only', text: 'The endpoint refuses plain HTTP connections, so an address that starts with http:// fails before your key is even checked.' },
    ],
    faq: [
      { q: 'What is my B2 region?', a: 'Look at the bucket’s endpoint in the B2 console. In s3.us-west-004.backblazeb2.com the region is us-west-004.' },
      { q: 'Do presigned URLs work with B2?', a: 'Yes, for downloads and uploads. Uploads with a presigned POST form aren’t supported.' },
      { q: 'How do I stop paying for old versions?', a: 'Set a lifecycle rule on the bucket, such as keeping only the last version or keeping older ones for a number of days. Cost Insights in Bucketdeck Pro shows what they cost now.' },
    ],
    price: 'b2',
  },
  {
    slug: 'wasabi-mac',
    name: 'Wasabi',
    short: 'Wasabi',
    heading: 'Browse Wasabi buckets on your Mac.',
    lede: 'A free, native app for the files you keep on Wasabi: folders, thumbnails, Quick Look and links that expire.',
    description: 'Connect a Mac to Wasabi with a free native app: the service URL for each region, how to create an access key, and what the minimum storage period does to deleted files.',
    endpoint: 'https://s3.REGION.wasabisys.com',
    region: 'The region the bucket was created in, such as us-east-1 or eu-central-1',
    tested: { ok: false, text: 'The endpoint is built in, but we haven’t run our live tests against Wasabi yet. Your keys stay read-only until you allow changes.' },
    keys: {
      steps: [
        'In the Wasabi console, open Access Keys and choose Create Access Key.',
        'Choose a sub-user rather than the root user, and give that user a policy for the buckets it needs.',
        'Copy both keys or download them as a CSV file.',
      ],
      note: 'You can’t see the secret key again later, and each user can have two keys at most.',
      page: 'https://docs.wasabi.com/docs/creating-a-new-access-key',
    },
    setup: 'Choose Wasabi and enter the bucket’s region. The endpoint follows it.',
    notes: [
      { title: 'The region has to be the bucket’s', text: 'Each region has its own service URL, and a bucket answers at the one it was created in. s3.wasabisys.com stands for us-east-1.' },
      { title: 'Deleting early isn’t free', text: 'Wasabi bills a deleted file for the rest of a minimum period, which depends on your plan. Ninety days is the usual one, so a file you delete after a week still costs you three months.' },
      { title: 'Policies look like Amazon’s', text: 'Wasabi reads the same policy language, down to arn:aws:s3 names, so a policy for one bucket works in both places.' },
    ],
    faq: [
      { q: 'Which Wasabi endpoint do I use?', a: 's3. plus your region plus .wasabisys.com, for example s3.eu-central-1.wasabisys.com for Amsterdam.' },
      { q: 'Can I keep my Mac backed up to Wasabi?', a: 'Yes, with Bucketdeck Pro: pick a folder, a bucket and a schedule. Files you delete on the Mac stay in the bucket. Remember the minimum period if you clean up often.' },
    ],
    price: 'wasabi',
  },
  {
    slug: 'digitalocean-spaces-mac',
    name: 'DigitalOcean Spaces',
    short: 'Spaces',
    heading: 'Your Spaces, without the control panel.',
    lede: 'Browse DigitalOcean Spaces like folders on your Mac. Preview files, fix their content types and share links that expire.',
    description: 'A free Mac app for DigitalOcean Spaces: the endpoint for each datacenter, how to make a key for one bucket, and how to turn on versioning, which the control panel can’t.',
    endpoint: 'https://REGION.digitaloceanspaces.com',
    region: 'Your Space’s datacenter, such as nyc3 or fra1',
    tested: { ok: false, text: 'The endpoint is built in, but we haven’t run our live tests against Spaces yet. Your keys stay read-only until you allow changes.' },
    keys: {
      steps: [
        'In the control panel, open Spaces Object Storage, then the Access Keys tab, and choose Create Access Key.',
        'Choose Limited access, tick the bucket, and set it to Read, or to Read/Write/Delete.',
        'Name the key, create it, and copy the access key and the secret.',
      ],
      note: 'The secret appears once. A limited key and a bucket policy can’t be used on the same bucket.',
      page: 'https://docs.digitalocean.com/products/spaces/how-to/manage-access/',
    },
    setup: 'Choose DigitalOcean Spaces and enter the datacenter. Leave the bucket’s name out of the endpoint: the address the control panel shows starts with it.',
    notes: [
      { title: 'Versioning exists, the switch doesn’t', text: 'Spaces keeps versions if you ask it to, but only through the API. With the AWS CLI:\naws s3api put-bucket-versioning --bucket my-space --versioning-configuration Status=Enabled --endpoint-url https://nyc3.digitaloceanspaces.com' },
      { title: 'No copies between regions', text: 'Spaces can’t copy a file from one region to another by itself. Copy between connections in Bucketdeck Pro can, because the file passes through your Mac.' },
      { title: 'The CDN address is for readers', text: 'Addresses with .cdn. in them serve cached copies. Connect to the plain endpoint, or you may see yesterday’s file.' },
    ],
    faq: [
      { q: 'What’s the endpoint of my Space?', a: 'The datacenter plus .digitaloceanspaces.com, for example https://fra1.digitaloceanspaces.com. The bucket’s name goes into its own field.' },
      { q: 'Can I limit a key to one Space?', a: 'Yes. Choose Limited access when you create it. An account can have 200 keys, so each person or program can have its own.' },
    ],
    price: 'spaces',
  },
  {
    slug: 'hetzner-object-storage-mac',
    name: 'Hetzner Object Storage',
    short: 'Hetzner',
    heading: 'Hetzner Object Storage, one window away.',
    lede: 'Hetzner’s console covers the basics and leaves the rest to S3 clients. This is one, made for the Mac and free.',
    description: 'Open Hetzner Object Storage on a Mac with a free native app: endpoints for fsn1, nbg1 and hel1, how to generate S3 credentials, and what each key can reach.',
    endpoint: 'https://LOCATION.your-objectstorage.com',
    region: 'The bucket’s location: fsn1, nbg1 or hel1',
    tested: { ok: false, text: 'The endpoint is built in, but we haven’t run our live tests against Hetzner yet. Your keys stay read-only until you allow changes.' },
    keys: {
      steps: [
        'In Hetzner Console, open the project that holds the bucket and choose Security.',
        'Open S3 Credentials and choose Generate credentials.',
        'Enter a description, then copy the access key and the secret key before you close the window.',
      ],
      note: 'The secret key can’t be shown again after that.',
      page: 'https://docs.hetzner.com/storage/object-storage/getting-started/generating-s3-keys/',
    },
    setup: 'Choose Hetzner Object Storage and enter the bucket’s location. Bucketdeck fills in the endpoint.',
    notes: [
      { title: 'Every key opens the whole project', text: 'A new key can read and write every bucket in its project, future ones too. To narrow it, add a bucket policy, or keep sensitive buckets in a project of their own. In Bucketdeck, a connection stays read-only until you turn on Allow changes.' },
      { title: 'Versioning and Object Lock work', text: 'You turn both on through the S3 API. With versioning on, Bucketdeck can show deleted files and bring them back.' },
      { title: 'You pay from the first bucket', text: 'There’s a base price for each account as soon as one bucket exists, even an empty one. It includes storage and traffic, shared by all your projects.' },
    ],
    faq: [
      { q: 'What are the Hetzner Object Storage endpoints?', a: 'fsn1.your-objectstorage.com for Falkenstein, nbg1.your-objectstorage.com for Nuremberg and hel1.your-objectstorage.com for Helsinki. your-objectstorage.com is the real domain, not a placeholder.' },
      { q: 'Is there encryption at rest?', a: 'Hetzner supports SSE-C, where you send your own key with every request. Bucketdeck can’t open files encrypted that way.' },
    ],
    price: 'hetzner',
  },
  {
    slug: 'minio-mac',
    name: 'MinIO',
    short: 'MinIO',
    heading: 'A real Mac app for your MinIO server.',
    lede: 'Point it at your server, on your desk or in your rack, and browse the buckets like folders. Tested with MinIO, RustFS, SeaweedFS and Garage.',
    description: 'A free, native Mac client for MinIO and other self-hosted S3 servers: endpoint and port, path-style addresses, access keys, and what works on RustFS, SeaweedFS and Garage.',
    endpoint: 'http://HOST:9000',
    region: 'us-east-1, unless your server was set up with another',
    tested: { ok: true, text: 'Browsing and the full write round trip pass live tests on MinIO RELEASE.2025-10-15, RustFS 1.0.4, SeaweedFS 4.50 and Garage 2.4.1.' },
    keys: {
      steps: [
        'Point the MinIO client at your server:\nmc alias set myminio http://HOST:9000 USER PASSWORD',
        'Create a key:\nmc admin accesskey create myminio',
        'Copy the access key and the secret key it prints.',
      ],
      note: 'The root user and password work as keys too, but they can do anything. A key of its own can be removed without touching the server.',
      page: 'https://docs.min.io/aistor/administration/iam/identity/',
    },
    setup: 'Choose Other S3-compatible and enter the address and port of the server. Leave addressing on Automatic: Bucketdeck uses path-style addresses for your own endpoints, which is what a server without wildcard DNS needs.',
    notes: [
      { title: '9000, not 9001', text: 'The S3 API usually listens on port 9000 and the web console on another, often 9001. If the app says the answer isn’t S3, it’s talking to the console.' },
      { title: 'Tags and versions', text: 'MinIO, RustFS and SeaweedFS answer the tagging and versioning calls. Garage has neither, so deletes are final there.' },
      { title: 'MinIO’s community edition has stopped', text: 'The project’s GitHub repository is archived and there are no new ready-made builds. Servers that run it keep working. If you’re moving on, the same connection settings work with the other three.' },
      { title: 'What does your own server cost?', text: 'Give Cost Insights your price per GB, and it splits your disks’ cost by folder like any provider’s bill.' },
    ],
    faq: [
      { q: 'Can I use plain HTTP?', a: 'Yes, for a server on your own network. Your secret key is never sent, only signatures, but the files themselves travel unencrypted. Use HTTPS for anything beyond your network.' },
      { q: 'Does it work behind a reverse proxy?', a: 'If the proxy passes on the host name and the path unchanged. A proxy that rewrites the path breaks the signature, and we haven’t tested any that do.' },
      { q: 'Can I use a certificate I signed myself?', a: 'macOS decides that. Add your certificate authority to Keychain Access and trust it, and Bucketdeck will too.' },
    ],
  },
];
