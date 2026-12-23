// Reads what a presigned URL says about itself. Nothing here needs, keeps or returns the signature.

export interface Presigned {
  version: 'Signature Version 4' | 'Signature Version 4A' | 'Signature Version 2';
  accessKeyId: string;
  /** From a session, so the link can end before its own date. */
  temporary: boolean;
  signedAt?: Date;
  expiresAt: Date;
  /** Seconds between the two. */
  lifetime?: number;
  region?: string;
  service?: string;
  signedHeaders: string[];
  operation?: string;
  versionId?: string;
  /** Response headers the link sets for whoever opens it. */
  overrides: [string, string][];
  problems: string[];
}

const week = 604_800;

/** The findings, or a sentence saying why there are none. */
export function readPresigned(input: string): Presigned | string {
  const text = input.trim().replace(/^["'<]+|["'>]+$/g, '').replaceAll('&amp;', '&');
  if (!text) return '';
  let query: Map<string, string>;
  try {
    query = new Map([...new URL(text).searchParams].map(([name, value]) => [name.toLowerCase(), value]));
  } catch {
    return 'This isn’t a complete URL. Paste it from https:// to the end.';
  }
  const overrides = [...query].filter(([name]) => name.startsWith('response-')).map(([name, value]): [string, string] => [name.slice(9), value]);
  const shared = { versionId: query.get('versionid'), operation: query.get('x-id'), overrides };
  const temporary = (id: string) => id.startsWith('ASIA') || query.has('x-amz-security-token');

  if (query.has('x-amz-algorithm') || query.has('x-amz-credential')) {
    const missing = ['X-Amz-Algorithm', 'X-Amz-Credential', 'X-Amz-Date', 'X-Amz-Expires', 'X-Amz-SignedHeaders', 'X-Amz-Signature'].filter((name) => !query.get(name.toLowerCase()));
    if (missing.length) return `Parts of the link are missing: ${missing.join(', ')}. It may have been cut off when it was copied.`;
    const multiRegion = query.get('x-amz-algorithm')!.includes('ECDSA');
    const [accessKeyId, , ...scope] = query.get('x-amz-credential')!.split('/');
    // SigV4A signs for a set of regions, so its scope has none.
    const [region, service] = multiRegion ? [query.get('x-amz-region-set'), scope[0]] : scope;
    const date = query.get('x-amz-date')!.match(/^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)Z$/);
    const lifetime = Number(query.get('x-amz-expires'));
    if (!date || !Number.isFinite(lifetime)) return 'The link’s date can’t be read. It may have been changed after it was signed.';
    const signedAt = new Date(Date.UTC(+date[1], +date[2] - 1, +date[3], +date[4], +date[5], +date[6]));
    const signedHeaders = query.get('x-amz-signedheaders')!.split(';').filter(Boolean);
    const extra = signedHeaders.filter((name) => name !== 'host');
    const problems = [
      ...(lifetime > week ? ['It asks for more than 7 days, the most Signature Version 4 allows. S3 rejects it.'] : []),
      ...(temporary(accessKeyId) ? ['It was signed with temporary credentials. When that session ends the link stops working, even if its own date is later.'] : []),
      ...(extra.length ? [`Whoever uses it must send the same ${extra.length === 1 ? 'header' : 'headers'}: ${extra.join(', ')}. A browser’s address bar can’t.`] : []),
    ];
    return {
      ...shared, version: multiRegion ? 'Signature Version 4A' : 'Signature Version 4', accessKeyId, temporary: temporary(accessKeyId),
      signedAt, lifetime, expiresAt: new Date(signedAt.getTime() + lifetime * 1000), region, service, signedHeaders, problems,
    };
  }

  if (query.has('awsaccesskeyid')) {
    const expires = Number(query.get('expires'));
    if (!expires || !query.get('signature')) return 'Parts of the link are missing. It may have been cut off when it was copied.';
    const accessKeyId = query.get('awsaccesskeyid')!;
    return {
      ...shared, version: 'Signature Version 2', accessKeyId, temporary: temporary(accessKeyId), expiresAt: new Date(expires * 1000), signedHeaders: [],
      problems: ['Signature Version 2 is the old format. Newer Amazon regions and some other services don’t accept it.'],
    };
  }
  if (query.has('key-pair-id')) return 'This is a CloudFront signed URL. CloudFront checks it, not S3, so its fields are different.';
  return 'This URL isn’t signed: it has no X-Amz-Signature. If it opens, the file is public.';
}

/** `2 days 4 hours`, the two largest units. */
export function duration(seconds: number): string {
  const units: [string, number][] = [['day', 86_400], ['hour', 3600], ['minute', 60], ['second', 1]];
  let left = Math.round(Math.abs(seconds));
  const parts: string[] = [];
  for (const [name, size] of units) {
    const count = Math.floor(left / size);
    left -= count * size;
    if (count) parts.push(`${count} ${name}${count === 1 ? '' : 's'}`);
    else if (parts.length) break;
    if (parts.length === 2) break;
  }
  return parts.join(' ') || '0 seconds';
}
