import { hex, MD5 } from './md5';

export const MiB = 1024 * 1024;
/** Part sizes that S3 clients use by default or offer, smallest first. */
const common = [5, 8, 10, 15, 16, 20, 25, 32, 50, 64, 100, 128, 200, 256, 500, 512, 1000, 1024].map((size) => size * MiB);

export interface ETag {
  hash: string;
  /** Parts it was uploaded in; none for a single upload. */
  parts?: number;
}

/** An ETag as S3, a console or a header shows it, or nothing if it isn't one. */
export function readETag(text: string): ETag | undefined {
  const match = text.trim().replace(/^etag:\s*/i, '').replace(/^W\//, '').replace(/^["']+|["']+$/g, '').match(/^([0-9a-f]{32})(?:-(\d{1,5}))?$/i);
  return match ? { hash: match[1].toLowerCase(), ...(match[2] && { parts: Number(match[2]) }) } : undefined;
}

/** The part sizes that would cut `bytes` into `parts`, likeliest first. */
export function partSizes(bytes: number, parts: number): number[] {
  if (parts < 1) return [];
  if (parts === 1) return [Math.max(bytes, 5 * MiB)];
  const fits = (size: number) => Math.ceil(bytes / size) === parts;
  // Clients that raise the part size for big files round it up to a whole MiB.
  const rounded = Math.ceil(bytes / parts / MiB) * MiB;
  // Others, Bucketdeck too, divide by the 10,000 parts S3 allows and stop there.
  return [...new Set([...common, rounded, Math.ceil(bytes / 10_000)])].filter((size) => size >= 5 * MiB && fits(size));
}

/** Hashes a file while it streams past: once whole, and once for each part size. */
export class ETagHasher {
  private readonly whole = new MD5();
  private readonly cuts: { size: number; part: MD5; filled: number; count: number; all: MD5 }[];

  constructor(sizes: number[]) {
    this.cuts = sizes.map((size) => ({ size, part: new MD5(), filled: 0, count: 0, all: new MD5() }));
  }

  update(data: Uint8Array) {
    this.whole.update(data);
    for (const cut of this.cuts) {
      for (let at = 0; at < data.length; ) {
        const take = Math.min(cut.size - cut.filled, data.length - at);
        cut.part.update(data.subarray(at, at + take));
        at += take;
        cut.filled += take;
        if (cut.filled === cut.size) this.close(cut);
      }
    }
  }

  finish(): { md5: string; multipart: { size: number; etag: string }[] } {
    return {
      md5: hex(this.whole.digest()),
      multipart: this.cuts.map((cut) => {
        if (cut.filled || !cut.count) this.close(cut);
        return { size: cut.size, etag: `${hex(cut.all.digest())}-${cut.count}` };
      }),
    };
  }

  private close(cut: ETagHasher['cuts'][number]) {
    cut.all.update(cut.part.digest());
    cut.part = new MD5();
    cut.filled = 0;
    cut.count++;
  }
}
