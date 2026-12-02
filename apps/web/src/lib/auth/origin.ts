export function getAppOrigin() {
  const configured = process.env.NEXT_PUBLIC_SITE_URL?.trim();
  if (configured) {
    try {
      const url = new URL(configured);
      const validOrigin = url.pathname === '/' && !url.search && !url.hash;
      const secureProtocol = url.protocol === 'https:' || (process.env.NODE_ENV !== 'production' && url.hostname === 'localhost' && url.protocol === 'http:');
      if (validOrigin && secureProtocol) return url.origin;
    } catch { /* invalid public URL */ }
  }
  return process.env.NODE_ENV === 'production' ? null : 'http://localhost:3000';
}
