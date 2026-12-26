import { describe, expect, setSystemTime, test } from 'bun:test';
import { createHash } from 'node:crypto';
import { readAddress, writeAddress, type Address } from './address';
import { corsRules, originProblem } from './cors';
import { ETagHasher, MiB, partSizes, readETag } from './etag';
import { lifecycle, lifecycleNote, lifecycleProblem } from './lifecycle';
import { hex, MD5 } from './md5';
import { bucketProblem, folderPrefix } from './names';
import { keyMail, readOrder } from './order';
import { policy } from './policy';
import { duration, readPresigned } from './presigned';

const r2 = '0123456789abcdef0123456789abcdef';

describe('addresses', () => {
  test.each([
    ['s3://photos/2026/a b.jpg', 'photos', '2026/a b.jpg', undefined],
    ['arn:aws:s3:::photos/2026/a.jpg', 'photos', '2026/a.jpg', undefined],
    ['arn:aws:s3:::photos', 'photos', '', undefined],
    ['https://photos.s3.eu-central-1.amazonaws.com/2026/a%20b.jpg', 'photos', '2026/a b.jpg', 's3.eu-central-1.amazonaws.com'],
    ['https://photos.s3.eu-central-1.amazonaws.com/a+b%2Bc.jpg', 'photos', 'a b+c.jpg', 's3.eu-central-1.amazonaws.com'],
    ['https://my.dotted.bucket.s3.us-west-2.amazonaws.com/x', 'my.dotted.bucket', 'x', 's3.us-west-2.amazonaws.com'],
    ['https://photos.s3.dualstack.eu-west-1.amazonaws.com/x', 'photos', 'x', 's3.eu-west-1.amazonaws.com'],
    ['https://photos.s3-eu-west-1.amazonaws.com/x', 'photos', 'x', 's3.eu-west-1.amazonaws.com'],
    ['https://photos.s3.amazonaws.com/x', 'photos', 'x', 's3.amazonaws.com'],
    ['https://s3.eu-west-1.amazonaws.com/photos/x/y', 'photos', 'x/y', 's3.eu-west-1.amazonaws.com'],
    ['https://photos.s3-accelerate.amazonaws.com/x', 'photos', 'x', 's3.amazonaws.com'],
    ['http://photos.s3-website.eu-central-1.amazonaws.com/x', 'photos', 'x', 's3.eu-central-1.amazonaws.com'],
    ['https://eu-central-1.console.aws.amazon.com/s3/object/photos?region=eu-central-1&prefix=2026/a%20b.jpg', 'photos', '2026/a b.jpg', 's3.eu-central-1.amazonaws.com'],
    ['https://s3.console.aws.amazon.com/s3/buckets/photos?region=us-east-1&prefix=2026/&showversions=false', 'photos', '2026/', 's3.us-east-1.amazonaws.com'],
    [`https://${r2}.r2.cloudflarestorage.com/photos/x`, 'photos', 'x', `${r2}.r2.cloudflarestorage.com`],
    [`https://photos.${r2}.eu.r2.cloudflarestorage.com/x`, 'photos', 'x', `${r2}.eu.r2.cloudflarestorage.com`],
    ['https://photos.s3.us-west-004.backblazeb2.com/x', 'photos', 'x', 's3.us-west-004.backblazeb2.com'],
    ['https://s3.wasabisys.com/photos/x', 'photos', 'x', 's3.us-east-1.wasabisys.com'],
    ['https://photos.nyc3.cdn.digitaloceanspaces.com/x', 'photos', 'x', 'nyc3.digitaloceanspaces.com'],
    ['https://photos.fsn1.your-objectstorage.com/x', 'photos', 'x', 'fsn1.your-objectstorage.com'],
    ['http://localhost:9000/photos/x+y', 'photos', 'x+y', 'localhost:9000'],
    ['photos.s3.eu-west-1.amazonaws.com/x', 'photos', 'x', 's3.eu-west-1.amazonaws.com'],
  ])('%s', (input, bucket, key, endpoint) => {
    const read = readAddress(input) as Address;
    expect([read.bucket, read.key, read.endpoint]).toEqual([bucket, key, endpoint]);
  });

  test('says what it can’t read', () => {
    for (const input of ['photos', 'arn:aws:s3:eu-west-1:123456789012:accesspoint/x', 'arn:aws:iam::1:user/x', 'https://s3.amazonaws.com/', 'https://console.aws.amazon.com/ec2/home', 'https://']) {
      expect(typeof readAddress(input)).toBe('string');
    }
  });

  test('writes every form, and reads each back', () => {
    const start = readAddress('s3://photos/2026/a b+ü.jpg') as Address;
    const forms = writeAddress(start, 's3.eu-central-1.amazonaws.com');
    expect(forms.virtualHosted).toBe('https://photos.s3.eu-central-1.amazonaws.com/2026/a%20b%2B%C3%BC.jpg');
    expect(forms.pathStyle).toBe('https://s3.eu-central-1.amazonaws.com/photos/2026/a%20b%2B%C3%BC.jpg');
    expect(forms.command).toBe("aws s3 cp 's3://photos/2026/a b+ü.jpg' . --region eu-central-1");
    for (const form of [forms.uri, forms.arn, forms.virtualHosted, forms.pathStyle, forms.console!]) {
      const { bucket, key } = readAddress(form) as Address;
      expect([bucket, key]).toEqual(['photos', '2026/a b+ü.jpg']);
    }
    const elsewhere = writeAddress({ ...start, key: '2026/', scheme: 'http' }, 'localhost:9000');
    expect(elsewhere.console).toBeUndefined();
    expect(elsewhere.command).toBe('aws s3 ls s3://photos/2026/ --endpoint-url http://localhost:9000');
  });
});

describe('presigned URLs', () => {
  const base = 'https://photos.s3.eu-central-1.amazonaws.com/a.jpg?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Date=20260102T030405Z';
  const v4 = `${base}&X-Amz-Credential=AKIAEXAMPLE%2F20260102%2Feu-central-1%2Fs3%2Faws4_request&X-Amz-Expires=3600&X-Amz-SignedHeaders=host&X-Amz-Signature=5ec2e7&response-content-disposition=attachment`;

  test('version 4', () => {
    const read = readPresigned(v4);
    if (typeof read === 'string') throw read;
    expect(read.expiresAt.toISOString()).toBe('2026-01-02T04:04:05.000Z');
    expect([read.region, read.service, read.accessKeyId, read.temporary]).toEqual(['eu-central-1', 's3', 'AKIAEXAMPLE', false]);
    expect(read.overrides).toEqual([['content-disposition', 'attachment']]);
    expect(read.problems).toEqual([]);
    expect(JSON.stringify(read)).not.toContain('5ec2e7');
  });

  test('warns about sessions, long lives and signed headers', () => {
    const read = readPresigned(v4.replace('AKIA', 'ASIA').replace('=3600', '=604801').replace('SignedHeaders=host', 'SignedHeaders=content-type%3Bhost'));
    expect(typeof read === 'string' ? read : read.problems.length).toBe(3);
  });

  test('version 2, unsigned and cut-off links', () => {
    const v2 = readPresigned('https://photos.s3.amazonaws.com/a.jpg?AWSAccessKeyId=AKIAEXAMPLE&Expires=1767323045&Signature=abc%3D');
    expect(typeof v2 === 'string' ? v2 : v2.expiresAt.toISOString()).toBe('2026-01-02T03:04:05.000Z');
    expect(readPresigned(base)).toContain('missing');
    expect(readPresigned('https://photos.s3.amazonaws.com/a.jpg')).toContain('isn’t signed');
    expect(readPresigned('a.jpg?X-Amz-Expires=1')).toContain('complete URL');
  });

  test('durations', () => {
    expect([duration(187_200), duration(3600), duration(61), duration(0.2)]).toEqual(['2 days 4 hours', '1 hour', '1 minute 1 second', '0 seconds']);
  });
});

describe('policies', () => {
  const options = { bucket: 'photos', prefix: 'press/', deletes: false, versions: false };
  test('a read key sees one folder and changes nothing', () => {
    const { Statement } = policy({ ...options, purpose: 'read' });
    expect(Statement[0].Condition).toEqual({ StringLike: { 's3:prefix': 'press/*' } });
    expect(Statement[2]).toMatchObject({ Resource: 'arn:aws:s3:::photos/press/*', Action: ['s3:GetObject'] });
    expect(JSON.stringify(Statement)).not.toMatch(/s3:(Put|Delete|Abort|\*)|Principal/);
  });
  test('a write key deletes only when asked', () => {
    expect(JSON.stringify(policy({ ...options, purpose: 'write' }))).not.toContain('Delete');
    expect(JSON.stringify(policy({ ...options, purpose: 'write', deletes: true }))).toContain('s3:DeleteObject"');
  });
  test('bucket policies', () => {
    expect(policy({ ...options, prefix: '', purpose: 'public' }).Statement[0]).toMatchObject({ Principal: '*', Action: 's3:GetObject', Resource: 'arn:aws:s3:::photos/*' });
    expect(policy({ ...options, purpose: 'https' }).Statement[0]).toMatchObject({ Effect: 'Deny', Resource: ['arn:aws:s3:::photos', 'arn:aws:s3:::photos/*'] });
  });
  test('names', () => {
    for (const name of ['', 'ab', 'Photos', 'my_bucket', '-photos', 'a..b', '10.0.0.1']) expect(bucketProblem(name)).toBeString();
    for (const name of ['photos', 'my.dotted-bucket.1']) expect(bucketProblem(name)).toBeUndefined();
    expect([folderPrefix(' /press/2026/ '), folderPrefix('/')]).toEqual(['press/2026/', '']);
  });
});

test('CORS', () => {
  for (const origin of ['example.com', 'https://example.com/', 'https://example.com/app', 'https://*.*.com']) expect(originProblem(origin)).toBeString();
  for (const origin of ['*', 'https://example.com', 'https://*.example.com', 'http://localhost:3000']) expect(originProblem(origin)).toBeUndefined();
  expect(corsRules({ origins: ['*'], methods: ['GET'], allowed: [], exposed: [], maxAge: 60 })).toEqual([{ AllowedOrigins: ['*'], AllowedMethods: ['GET'], MaxAgeSeconds: 60 }]);
});

test('lifecycle rules', () => {
  const none = { prefix: '', moveClass: 'STANDARD_IA' } as const;
  expect(lifecycleProblem(none)).toBeString();
  expect(lifecycleProblem({ ...none, moveDays: 0.5 })).toBeString();
  expect(lifecycleProblem({ ...none, moveDays: 7 })).toBeUndefined();
  expect(lifecycleNote({ ...none, moveDays: 30, deleteDays: 40 })).toContain('at least 30 days');
  expect(lifecycleNote({ ...none, moveDays: 30, deleteDays: 60 })).toBeUndefined();
  expect(lifecycleProblem({ ...none, moveDays: 90, deleteDays: 60 })).toBeString();
  const [rule] = lifecycle({ ...none, prefix: 'logs/', abortDays: 7, versionDays: 30, deleteDays: 365 }).Rules;
  expect(rule).toEqual({
    ID: 'tidy-logs', Status: 'Enabled', Filter: { Prefix: 'logs/' },
    AbortIncompleteMultipartUpload: { DaysAfterInitiation: 7 }, Expiration: { Days: 365 }, NoncurrentVersionExpiration: { NoncurrentDays: 30 },
  });
  expect(lifecycle({ ...none, versionDays: 30 }).Rules[0]).toMatchObject({ Expiration: { ExpiredObjectDeleteMarker: true } });
});

describe('ETags', () => {
  const md5 = (data: Uint8Array) => createHash('md5').update(data).digest();
  const noise = (length: number) => Uint8Array.from({ length }, (_, i) => (i * 7919) >> 3);

  test('MD5 agrees with OpenSSL at every block edge', () => {
    for (const length of [0, 1, 55, 56, 57, 63, 64, 65, 119, 120, 128, 1000]) expect(hex(new MD5().update(noise(length)).digest())).toBe(md5(noise(length)).toString('hex'));
    const pieces = new MD5();
    for (let at = 0; at < 1000; at += 37) pieces.update(noise(1000).subarray(at, at + 37));
    expect(hex(pieces.digest())).toBe(md5(noise(1000)).toString('hex'));
  });

  test('multipart, streamed in chunks that don’t match the parts', () => {
    const file = noise(12 * MiB + 345);
    const hasher = new ETagHasher([5 * MiB, 8 * MiB]);
    for (let at = 0; at < file.length; at += 700_001) hasher.update(file.subarray(at, at + 700_001));
    const { md5: whole, multipart } = hasher.finish();
    const expected = (size: number) => {
      const parts = [];
      for (let at = 0; at < file.length; at += size) parts.push(md5(file.subarray(at, at + size)));
      return `${md5(Buffer.concat(parts)).toString('hex')}-${parts.length}`;
    };
    expect(whole).toBe(md5(file).toString('hex'));
    expect(multipart).toEqual([5, 8].map((size) => ({ size: size * MiB, etag: expected(size * MiB) })));
  });

  test('reading ETags and guessing part sizes', () => {
    const hash = 'd41d8cd98f00b204e9800998ecf8427e';
    expect(readETag(`ETag: "${hash.toUpperCase()}-3"`)).toEqual({ hash, parts: 3 });
    expect(readETag(hash)).toEqual({ hash });
    expect(readETag('nonsense')).toBeUndefined();
    expect(partSizes(100 * MiB, 13)).toEqual([8 * MiB]);
    expect(partSizes(100 * MiB, 7)).toEqual([15, 16].map((size) => size * MiB));
    expect(partSizes(100 * MiB, 3)).toContain(34 * MiB);
    expect(partSizes(10, 900)).toEqual([]);
  });
});

describe('orders', () => {
  const key = 'BUCKETDECK-eyJpZCI6IjEifQ.c2ln_-';
  /** Answers with each reply in turn, the last one for good, and counts the questions. */
  const look = async (...replies: (Response | Error)[]) => {
    const asked: string[] = [];
    let waits = 0;
    let now = Date.now();
    const order = await readOrder(
      'https://shop.test',
      'a/b&c',
      () => waits++,
      async (url) => {
        asked.push(url);
        const reply = replies[Math.min(asked.length, replies.length) - 1];
        if (reply instanceof Error) throw reply;
        return reply.clone();
      },
      async (ms) => void setSystemTime((now += ms)),
    );
    setSystemTime();
    return { order, asked, waits };
  };
  const status = (code: number) => new Response(null, { status: code });

  test('a paid order has its key', async () => {
    const { order, asked } = await look(Response.json({ key, name: ' Ada ' }));
    expect(order).toEqual({ state: 'ready', key, name: 'Ada' });
    expect(asked).toEqual(['https://shop.test/license?checkout=a%2Fb%26c']);
  });
  test('a payment on its way is asked about until it arrives', async () => {
    const { order, waits } = await look(status(202), status(202), Response.json({ key, name: '' }));
    expect([order.state, waits]).toEqual(['ready', 2]);
  });
  test('a dropped connection or a failing shop is tried again, three times', async () => {
    const { order, asked } = await look(new TypeError('offline'), status(503), Response.json({ key, name: '' }));
    expect([order.state, asked.length]).toEqual(['ready', 3]);
    expect((await look(new TypeError('offline'))).asked.length).toBe(4);
  });
  test('and for two minutes at most', async () => {
    const { order, asked } = await look(status(202));
    expect([order.state, asked.length]).toEqual(['waiting', 40]);
  });
  test.each([
    [status(404), 'missing'],
    [status(410), 'refunded'],
    [status(500), 'problem'],
    [new Response('<html>'), 'problem'],
    [Response.json(null), 'problem'],
    [Response.json({ key: 'javascript:alert(1)', name: 'x' }), 'problem'],
    [new TypeError('offline'), 'problem'],
  ] as const)('%p', async (reply, state) => {
    expect((await look(reply)).order.state).toBe(state);
  });
  test('the key can be mailed to yourself, and to nobody else', () => {
    const mail = new URL(keyMail(key));
    expect([mail.protocol, mail.pathname]).toEqual(['mailto:', '']);
    expect(mail.searchParams.get('body')).toStartWith(`${key}\n\nTo enter it`);
    expect(mail.searchParams.get('subject')).toBe('My Bucketdeck Pro license key');
  });
});
