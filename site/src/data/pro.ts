/** One-time price in US dollars. Shown on the site only; the app never names a price. */
export const price = 29;
export const trialDays = 14;

/**
 * The checkout link of the payment provider. While it is null the site offers the trial and says the shop isn't
 * open yet, instead of showing a Buy button that leads nowhere.
 */
export const checkoutURL: string | null = 'https://buy.stripe.com/8x228q8ZV1Um1kxgR08Ra00';
/** Where buyers write about an order. Null shows the public issue tracker instead. */
export const supportEmail: string | null = 'bucketdeck@koative.com';
