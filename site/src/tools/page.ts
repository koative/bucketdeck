// What the tool pages share in the browser.
export const field = <T extends HTMLElement = HTMLInputElement>(id: string) => document.getElementById(id) as T;

/** Shows `text`, or hides the row it belongs to when there is none. */
export function put(id: string, text: string | undefined) {
  const place = document.getElementById(id)!;
  place.textContent = text ?? '';
  (place.closest<HTMLElement>('[data-row]') ?? place).hidden = !text;
}

document.addEventListener('click', async ({ target }) => {
  const button = (target as Element).closest<HTMLButtonElement>('[data-copy]');
  if (!button) return;
  const label = button.textContent;
  try {
    await navigator.clipboard.writeText(document.getElementById(button.dataset.copy!)!.textContent!);
    button.textContent = 'Copied';
  } catch {
    button.textContent = 'Press ⌘C';
    getSelection()?.selectAllChildren(document.getElementById(button.dataset.copy!)!);
  }
  setTimeout(() => (button.textContent = label), 1600);
});
