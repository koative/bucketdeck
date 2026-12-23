export interface LifecycleOptions {
  /** With its slash, or empty for the whole bucket. */
  prefix: string;
  /** Each action's days; undefined leaves it out. */
  abortDays?: number;
  versionDays?: number;
  /** Newest earlier versions to keep whatever their age. */
  keepVersions?: number;
  moveDays?: number;
  moveClass: StorageClass;
  deleteDays?: number;
}

export type StorageClass = keyof typeof storageClasses;

/** The least days a file is billed for in each class. */
export const storageClasses = {
  STANDARD_IA: { name: 'Standard-IA', minimum: 30 },
  ONEZONE_IA: { name: 'One Zone-IA', minimum: 30 },
  INTELLIGENT_TIERING: { name: 'Intelligent-Tiering', minimum: 0 },
  GLACIER_IR: { name: 'Glacier Instant Retrieval', minimum: 90 },
  GLACIER: { name: 'Glacier Flexible Retrieval', minimum: 90 },
  DEEP_ARCHIVE: { name: 'Glacier Deep Archive', minimum: 180 },
} as const;

export function lifecycleProblem({ moveDays, deleteDays, keepVersions, ...rest }: LifecycleOptions): string | undefined {
  const days = [rest.abortDays, rest.versionDays, moveDays, deleteDays].filter((value) => value !== undefined);
  if (!days.length) return 'Turn on at least one action.';
  if (days.some((value) => !Number.isInteger(value) || value < 1)) return 'Days are whole numbers from 1.';
  if (keepVersions !== undefined && (!Number.isInteger(keepVersions) || keepVersions < 0 || keepVersions > 100)) return 'S3 can keep between 1 and 100 earlier versions.';
  if (moveDays !== undefined && deleteDays !== undefined && deleteDays <= moveDays) return 'Delete files later than you move them.';
}

/** What the rule costs that isn't obvious from it, or nothing. */
export function lifecycleNote({ moveDays, moveClass, deleteDays }: LifecycleOptions): string | undefined {
  const { name, minimum } = storageClasses[moveClass];
  if (moveDays && deleteDays && deleteDays - moveDays < minimum) {
    return `${name} bills every file for at least ${minimum} days, and these leave it after ${deleteDays - moveDays}.`;
  }
}

/** Actions share one rule, as S3 allows, so there's one thing to switch off later. */
export function lifecycle({ prefix, abortDays, versionDays, keepVersions, moveDays, moveClass, deleteDays }: LifecycleOptions) {
  return {
    Rules: [
      {
        ID: prefix ? `tidy-${prefix.slice(0, -1).replace(/[^\w-]+/g, '-')}` : 'tidy',
        Status: 'Enabled',
        Filter: { Prefix: prefix },
        ...(abortDays && { AbortIncompleteMultipartUpload: { DaysAfterInitiation: abortDays } }),
        ...(moveDays && { Transitions: [{ Days: moveDays, StorageClass: moveClass }] }),
        ...(deleteDays
          ? { Expiration: { Days: deleteDays } }
          : // Once the last version is gone, its delete marker is only clutter. S3 doesn't take this next to Days.
            versionDays && !keepVersions && { Expiration: { ExpiredObjectDeleteMarker: true } }),
        ...(versionDays && { NoncurrentVersionExpiration: { NoncurrentDays: versionDays, ...(keepVersions && { NewerNoncurrentVersions: keepVersions }) } }),
      },
    ],
  };
}
