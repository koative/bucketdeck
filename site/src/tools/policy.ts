export type Purpose = 'read' | 'write' | 'public' | 'https';

export interface PolicyOptions {
  purpose: Purpose;
  bucket: string;
  /** With its slash, or empty for the whole bucket. */
  prefix: string;
  /** For `write`. */
  deletes: boolean;
  /** For `read` and `write`: see and restore earlier versions. */
  versions: boolean;
}

interface Statement {
  Sid: string;
  Effect: 'Allow' | 'Deny';
  Principal?: '*';
  Action: string | string[];
  Resource: string | string[];
  Condition?: object;
}

/** A bucket policy is attached to the bucket; the others to a user or role. */
export const isBucketPolicy = (purpose: Purpose) => purpose === 'public' || purpose === 'https';

export function policy({ purpose, bucket, prefix, deletes, versions }: PolicyOptions): { Version: string; Statement: Statement[] } {
  const arn = `arn:aws:s3:::${bucket}`;
  const objects = `${arn}/${prefix}*`;
  const Version = '2012-10-17';
  if (purpose === 'public') {
    return { Version, Statement: [{ Sid: 'PublicRead', Effect: 'Allow', Principal: '*', Action: 's3:GetObject', Resource: objects }] };
  }
  if (purpose === 'https') {
    return {
      Version,
      Statement: [{ Sid: 'DenyPlainHTTP', Effect: 'Deny', Principal: '*', Action: 's3:*', Resource: [arn, `${arn}/*`], Condition: { Bool: { 'aws:SecureTransport': 'false' } } }],
    };
  }
  const writes = purpose === 'write';
  const list = ['s3:ListBucket', ...(versions ? ['s3:ListBucketVersions'] : [])];
  // These two know no prefix, so a condition on it would deny them.
  const about = ['s3:GetBucketLocation', ...(versions ? ['s3:GetBucketVersioning'] : []), ...(writes ? ['s3:ListBucketMultipartUploads'] : [])];
  return {
    Version,
    Statement: [
      { Sid: 'ListFiles', Effect: 'Allow', Action: list, Resource: arn, ...(prefix && { Condition: { StringLike: { 's3:prefix': `${prefix}*` } } }) },
      { Sid: 'AboutTheBucket', Effect: 'Allow', Action: about, Resource: arn },
      {
        Sid: writes ? 'ReadAndWriteFiles' : 'ReadFiles', Effect: 'Allow', Resource: objects,
        Action: [
          's3:GetObject',
          ...(versions ? ['s3:GetObjectVersion'] : []),
          ...(writes ? ['s3:PutObject', 's3:AbortMultipartUpload', 's3:ListMultipartUploadParts'] : []),
          ...(writes && deletes ? ['s3:DeleteObject'] : []),
        ],
      },
    ],
  };
}
