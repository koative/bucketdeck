import { ETagHasher } from './etag';

export type FromWorker = { done: number } | { result: ReturnType<ETagHasher['finish']> } | { failed: true };

// Off the main thread, so the page stays usable while a big file is read.
addEventListener('message', async ({ data: { file, sizes } }: MessageEvent<{ file: File; sizes: number[] }>) => {
  const reply = (message: FromWorker) => postMessage(message);
  try {
    const hasher = new ETagHasher(sizes);
    const reader = file.stream().getReader();
    let done = 0;
    let told = 0;
    for (let chunk = await reader.read(); !chunk.done; chunk = await reader.read()) {
      hasher.update(chunk.value);
      done += chunk.value.length;
      if (performance.now() - told > 80) {
        told = performance.now();
        reply({ done });
      }
    }
    reply({ result: hasher.finish() });
  } catch {
    // The file was moved, changed or its disk went away while it was read.
    reply({ failed: true });
  }
});
