interface Release {
  tag_name: string;
  published_at: string;
}

let answer: Promise<Release[]> | undefined;

/** Published releases, newest first; empty when GitHub can't be reached while building. */
export function releases(): Promise<Release[]> {
  answer ??= fetch('https://api.github.com/repos/koative/bucketdeck/releases?per_page=100', {
    headers: {
      Accept: 'application/vnd.github+json',
      ...(process.env.GITHUB_TOKEN ? { Authorization: `Bearer ${process.env.GITHUB_TOKEN}` } : {}),
    },
    signal: AbortSignal.timeout(10_000),
  })
    .then(async (response) =>
      response.ok
        ? ((await response.json()) as (Release & { draft: boolean; prerelease: boolean })[]).filter(
            (release) => !release.draft && !release.prerelease,
          )
        : [],
    )
    .catch(() => []);
  return answer;
}
