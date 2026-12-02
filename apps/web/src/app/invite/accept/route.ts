import { createHash } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { createAdminClient } from '@/lib/supabase/admin';
import { createClient } from '@/lib/supabase/server';

export async function GET(request: NextRequest) {
  const token = request.nextUrl.searchParams.get('token') ?? '';
  if (!/^[A-Za-z0-9_-]{32,128}$/.test(token)) return NextResponse.redirect(new URL('/login?error=invitation', request.url));
  const supabase = await createClient(); const admin = createAdminClient();
  if (!supabase || !admin) return NextResponse.redirect(new URL('/login?error=configuration', request.url));
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return NextResponse.redirect(new URL(`/login?next=${encodeURIComponent(request.nextUrl.pathname + request.nextUrl.search)}`, request.url));
  if (!user.email || !user.email_confirmed_at || !user.identities?.some((identity) => identity.provider === 'google')) {
    return NextResponse.redirect(new URL('/login?error=google', request.url));
  }
  const tokenHash = createHash('sha256').update(token).digest('hex');
  const { data: workspaceId, error } = await admin.rpc('accept_user_invitation', { p_token_hash: tokenHash, p_user_id: user.id, p_email: user.email });
  if (error || !workspaceId) return NextResponse.redirect(new URL('/invite?error=invalid', request.url));
  return NextResponse.redirect(new URL('/select-channel', request.url));
}
