/** What the shop says about a checkout. */
export type Order = { state: 'ready'; key: string; name: string } | { state: 'waiting' | 'missing' | 'refunded' | 'problem' };

const pause = (ms: number) => new Promise<void>((done) => setTimeout(done, ms));

/** Asks the shop for a checkout's license. While the payment is being confirmed it asks every 3 seconds, for 2 minutes. */
export async function readOrder(
  shop: string,
  checkout: string,
  onWaiting: () => void,
  ask: (url: string, init: RequestInit) => Promise<Response> = fetch,
  wait = pause,
): Promise<Order> {
  const url = `${shop}/license?checkout=${encodeURIComponent(checkout)}`;
  const end = Date.now() + 120_000;
  // The buyer has just paid, so a dropped connection or a failing shop gets three more tries.
  let retries = 3;
  try {
    while (Date.now() < end) {
      const answer = await ask(url, { cache: 'no-store', signal: AbortSignal.timeout(15_000) }).catch(() => undefined);
      if (!answer || answer.status >= 500) {
        if (retries-- === 0) return { state: 'problem' };
        await wait(3000);
        continue;
      }
      if (answer.status === 404) return { state: 'missing' };
      if (answer.status === 410) return { state: 'refunded' };
      if (answer.status === 200) {
        const { key, name } = await answer.json();
        // The key becomes a link, so only the shape the app accepts gets through.
        if (!/^BUCKETDECK-[\w-]+\.[\w-]+$/.test(key)) return { state: 'problem' };
        return { state: 'ready', key, name: typeof name === 'string' ? name.trim() : '' };
      }
      if (answer.status !== 202) return { state: 'problem' };
      onWaiting();
      await wait(3000);
    }
    return { state: 'waiting' };
  } catch {
    return { state: 'problem' };
  }
}

/** A draft in the buyer's own mail app, with no recipient: the key goes only where they send it. */
export function keyMail(key: string) {
  const subject = 'My Bucketdeck Pro license key';
  const body = `${key}\n\nTo enter it, open Bucketdeck, choose Settings, then Pro, and paste the key. It works on every Mac you use yourself.\n\nhttps://bucketdeck.com/support/\n`;
  return `mailto:?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(body)}`;
}
