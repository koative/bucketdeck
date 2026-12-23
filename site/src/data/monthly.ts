// Used while building and in the browser, so it imports nothing.
export interface Service {
  id: string;
  name: string;
  currency: 'USD' | 'EUR';
  /** Per GB and month. */
  perGB: number;
  /** Bytes in the service's idea of a GB. */
  gigabyte: number;
  /** Charged per month whatever is stored, with `included` GB inside it. */
  base?: number;
  included?: number;
  /** Not charged at all. */
  free?: number;
  note?: string;
}

/** What `gigabytes` (1 GB = 1,000,000,000 bytes, as Finder counts) cost to keep for a month. */
export function monthly(service: Service, gigabytes: number): number {
  const units = (gigabytes * 1e9) / service.gigabyte;
  if (service.base) return service.base + Math.max(0, units - (service.included ?? 0)) * service.perGB;
  return Math.max(0, units - (service.free ?? 0)) * service.perGB;
}

export const money = (amount: number, currency: Service['currency']) =>
  new Intl.NumberFormat('en-US', { style: 'currency', currency, maximumFractionDigits: amount >= 1000 ? 0 : 2 }).format(amount);
