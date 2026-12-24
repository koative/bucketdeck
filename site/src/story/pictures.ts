const pictures = import.meta.glob<{ default: ImageMetadata }>('../assets/set/*.webp', { eager: true });

/** A picture of the set, by the name docs/demo-assets/pack.ts gave it. */
export function picture(name: string) {
  const found = pictures[`../assets/set/${name}.webp`];
  if (!found) throw new Error(`${name}.webp is missing: render it as docs/demo-assets/README.md says`);
  return found.default;
}
