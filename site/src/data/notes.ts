import { releases } from './releases';

interface File {
  file: string;
  compiledContent: () => Promise<string>;
}
const files = Object.values(import.meta.glob<File>('../../../docs/releases/v*.md', { eager: true }));
const parts = (version: string) => version.slice(1).split('.').map(Number);

/** Release notes, newest first. The date is missing until the version is published. */
export async function releaseNotes() {
  const published = new Map((await releases()).map((release) => [release.tag_name, release.published_at]));
  const notes = await Promise.all(
    files.map(async ({ file, compiledContent }) => {
      const version = file.split('/').pop()!.replace('.md', '');
      // The title and the install steps are the same in every file.
      const html = (await compiledContent()).replace(/^\s*<h1[\s\S]*?<\/h1>/, '').split(/<h2 id="install"/)[0].trim();
      return { version, html, date: published.get(version) };
    }),
  );
  return notes.sort((a, b) => {
    const [x, y] = [parts(a.version), parts(b.version)];
    return y[0] - x[0] || y[1] - x[1] || y[2] - x[2];
  });
}
