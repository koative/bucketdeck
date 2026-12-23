/** What's wrong with a bucket name, by Amazon's naming rules, or nothing. */
export function bucketProblem(name: string): string | undefined {
  if (!name) return 'Enter a bucket name.';
  if (name.length < 3 || name.length > 63) return 'A bucket name has 3 to 63 characters.';
  if (/[A-Z]/.test(name)) return 'A bucket name has no capital letters.';
  if (/[^a-z0-9.-]/.test(name)) return 'A bucket name has only letters, numbers, dots and hyphens.';
  if (!/^[a-z0-9].*[a-z0-9]$/.test(name)) return 'A bucket name starts and ends with a letter or a number.';
  if (name.includes('..')) return 'A bucket name can’t have two dots in a row.';
  if (/^\d+\.\d+\.\d+\.\d+$/.test(name)) return 'A bucket name can’t look like an IP address.';
}

/** A folder as S3 sees it: no slash in front, one behind, nothing for the whole bucket. */
export const folderPrefix = (text: string) => {
  const clean = text.trim().replace(/^\/+|\/+$/g, '');
  return clean && `${clean}/`;
};

/** An argument for a POSIX shell. */
export const quoted = (text: string) => (/^[\w@%+=:,./-]+$/.test(text) ? text : `'${text.replaceAll("'", `'\\''`)}'`);
