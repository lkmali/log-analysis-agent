/**
 * Whether auth cookies get the `Secure` flag. Browsers silently drop Secure cookies
 * set over plain HTTP, so a production build served on http:// (e.g. a bare EC2 IP)
 * could never stay signed in. Set COOKIE_SECURE=false until HTTPS is in front.
 */
export function cookieSecure(): boolean {
  const v = process.env.COOKIE_SECURE?.trim().toLowerCase();
  if (v === "true" || v === "1") return true;
  if (v === "false" || v === "0") return false;
  return process.env.NODE_ENV === "production";
}
