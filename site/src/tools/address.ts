// Reads any way of writing an S3 address and writes it in all the others.
import { quoted } from './names';

export interface Address {
  bucket: string;
  key: string;
  /** The service's host without the bucket, with its port: `s3.eu-central-1.amazonaws.com`. */
  endpoint?: string;
  /** `http` only where the address said so. */
  scheme: 'https' | 'http';
  region?: string;
  versionId?: string;
  /** What the address was written as. */
  form: string;
  signed: boolean;
}

export const encodeKey = (key: string) =>
  key.split('/').map((part) => encodeURIComponent(part).replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`)).join('/');

function decode(text: string): string {
  try {
    return decodeURIComponent(text);
  } catch {
    return text;
  }
}

const REGION = '[a-z]{2}(?:-[a-z]+)+-\\d+';

/** Splits a host into bucket and endpoint; no bucket means the address is path-style. */
function splitHost(host: string): { bucket?: string; endpoint: string; region?: string } | undefined {
  let match = host.match(new RegExp(`^(?:(.+)\\.)?s3(?:[.-]dualstack)?(?:[.-](${REGION}))?\\.amazonaws\\.com(\\.cn)?$`));
  if (match) {
    const region = match[2];
    return { bucket: match[1], region, endpoint: region ? `s3.${region}.amazonaws.com${match[3] ?? ''}` : 's3.amazonaws.com' };
  }
  match = host.match(/^(.+)\.s3-accelerate(?:\.dualstack)?\.amazonaws\.com$/);
  if (match) return { bucket: match[1], endpoint: 's3.amazonaws.com' };
  match = host.match(new RegExp(`^(.+)\\.s3-website[.-](${REGION})\\.amazonaws\\.com$`));
  if (match) return { bucket: match[1], region: match[2], endpoint: `s3.${match[2]}.amazonaws.com` };
  match = host.match(/^(?:(.+)\.)?([0-9a-f]{32}(?:\.(?:eu|fedramp))?\.r2\.cloudflarestorage\.com)$/);
  if (match) return { bucket: match[1], region: 'auto', endpoint: match[2] };
  match = host.match(/^(?:(.+)\.)?(s3\.([a-z0-9-]+)\.(?:backblazeb2|wasabisys)\.com)$/);
  if (match) return { bucket: match[1], region: match[3], endpoint: match[2] };
  match = host.match(/^(?:(.+)\.)?s3\.wasabisys\.com$/);
  if (match) return { bucket: match[1], region: 'us-east-1', endpoint: 's3.us-east-1.wasabisys.com' };
  match = host.match(/^(?:(.+)\.)?([a-z]{3}\d)(?:\.cdn)?\.digitaloceanspaces\.com$/);
  if (match) return { bucket: match[1], region: match[2], endpoint: `${match[2]}.digitaloceanspaces.com` };
  match = host.match(/^(?:(.+)\.)?(([a-z]{3}\d)\.your-objectstorage\.com)$/);
  if (match) return { bucket: match[1], region: match[3], endpoint: match[2] };
}

export function regionOf(endpoint: string): string | undefined {
  return splitHost(endpoint)?.region;
}

export const isAmazon = (endpoint: string) => /(^|\.)amazonaws\.com(\.cn)?$/.test(endpoint);

/** The address, or a sentence saying what is wrong with it. */
export function readAddress(input: string): Address | string {
  const text = input.trim().replace(/^["'<]+|["'>]+$/g, '');
  if (!text) return '';

  const uri = text.match(/^s3[an]?:\/\/([^/]+)\/?([\s\S]*)$/i);
  if (uri) {
    if (uri[1].startsWith('arn:')) return 'This names an access point, not a bucket. Paste the address of the bucket behind it.';
    return { bucket: uri[1], key: uri[2], scheme: 'https', form: 'S3 URI', signed: false };
  }

  if (/^arn:/i.test(text)) {
    const arn = text.match(/^arn:(aws[\w-]*):s3:::([^/]+)\/?([\s\S]*)$/);
    if (!arn) return 'This ARN isn’t for a bucket or an object. Those look like arn:aws:s3:::bucket/key.';
    return { bucket: arn[2], key: arn[3], scheme: 'https', form: 'ARN', signed: false, ...(arn[1] === 'aws-cn' && { endpoint: 's3.cn-north-1.amazonaws.com.cn', region: 'cn-north-1' }) };
  }

  let url: URL;
  try {
    url = new URL(/^https?:\/\//i.test(text) ? text : `https://${text}`);
  } catch {
    return 'This doesn’t look like an S3 address.';
  }
  const path = url.pathname.slice(1);
  const query = url.searchParams;

  if (/(^|\.)console\.(aws\.amazon\.com|amazonaws\.cn|amazonaws-us-gov\.com)$/.test(url.hostname)) {
    const page = path.match(/^s3\/(buckets|object)\/([^/]+)/);
    if (!page) return 'This console page isn’t about a bucket or an object.';
    const region = query.get('region') ?? undefined;
    return {
      bucket: decode(page[2]), key: query.get('prefix') ?? '', scheme: 'https', form: 'Console link', signed: false,
      versionId: query.get('versionId') ?? undefined, region, endpoint: region && `s3.${region}.amazonaws.com`,
    };
  }

  const known = splitHost(url.hostname);
  const amazon = known && isAmazon(known.endpoint);
  // Amazon reads a plus sign in a path as a space, and its console writes spaces that way.
  const keyFrom = (part: string) => decode(amazon ? part.replaceAll('+', '%20') : part);
  const rest = {
    scheme: url.protocol === 'http:' && !known ? ('http' as const) : ('https' as const),
    endpoint: known?.endpoint ?? url.host,
    region: known?.region,
    versionId: query.get('versionId') ?? undefined,
    signed: query.has('X-Amz-Signature') || (query.has('Signature') && query.has('AWSAccessKeyId')),
  };
  if (known?.bucket) return { bucket: known.bucket, key: keyFrom(path), form: 'Virtual-hosted URL', ...rest };
  if (!known && !url.hostname.includes('.') && url.hostname !== 'localhost') return 'This doesn’t look like an S3 address.';
  const [bucket, ...key] = path.split('/');
  if (!bucket) return 'This is an endpoint. Add a bucket after it.';
  return { bucket: decode(bucket), key: keyFrom(key.join('/')), form: 'Path-style URL', ...rest };
}

export interface Forms {
  uri: string;
  arn: string;
  virtualHosted: string;
  pathStyle: string;
  console?: string;
  command: string;
}

export function writeAddress({ bucket, key, scheme, versionId }: Address, endpoint: string): Forms {
  const region = regionOf(endpoint);
  const china = endpoint.endsWith('.cn');
  const amazon = isAmazon(endpoint);
  const path = encodeKey(key) + (versionId ? `?versionId=${encodeURIComponent(versionId)}` : '');
  const uri = `s3://${bucket}/${key}`;
  const isFolder = !key || key.endsWith('/');
  const target = amazon ? (region ? ` --region ${region}` : '') : ` --endpoint-url ${scheme}://${endpoint}`;
  return {
    uri,
    arn: `arn:${china ? 'aws-cn' : region?.startsWith('us-gov-') ? 'aws-us-gov' : 'aws'}:s3:::${bucket}${key && `/${key}`}`,
    virtualHosted: `${scheme}://${bucket}.${endpoint}/${path}`,
    pathStyle: `${scheme}://${endpoint}/${bucket}/${path}`,
    ...(amazon && {
      console: `https://${region ? `${region}.` : ''}console.${china ? 'amazonaws.cn' : region?.startsWith('us-gov-') ? 'amazonaws-us-gov.com' : 'aws.amazon.com'}/s3/${isFolder ? 'buckets' : 'object'}/${bucket}?${new URLSearchParams({ ...(region && { region }), ...(key && { prefix: key }), ...(versionId && { versionId }) })}`,
    }),
    command: isFolder ? `aws s3 ls ${quoted(uri)}${target}` : `aws s3 cp ${quoted(uri)} .${target}`,
  };
}
