export interface CorsOptions {
  origins: string[];
  methods: string[];
  /** Request headers a page may send. */
  allowed: string[];
  /** Response headers a page may read. */
  exposed: string[];
  maxAge: number;
}

/** What's wrong with an origin, or nothing. Browsers send `https://example.com`, so anything longer never matches. */
export function originProblem(origin: string): string | undefined {
  if (origin === '*') return;
  if (origin.split('*').length > 2) return `${origin} has more than one *. S3 allows one.`;
  if (!/^https?:\/\//.test(origin)) return `${origin} needs https:// or http:// in front.`;
  if (/^https?:\/\/[^/]+\/$/.test(origin)) return `${origin} ends with a slash. Browsers send origins without one, so it would never match.`;
  if (/^https?:\/\/[^/]+\/./.test(origin)) return `${origin} has a path. An origin is only the scheme, the host and the port.`;
}

export const corsRules = ({ origins, methods, allowed, exposed, maxAge }: CorsOptions) => [
  {
    AllowedOrigins: origins,
    AllowedMethods: methods,
    ...(allowed.length && { AllowedHeaders: allowed }),
    ...(exposed.length && { ExposeHeaders: exposed }),
    MaxAgeSeconds: maxAge,
  },
];
