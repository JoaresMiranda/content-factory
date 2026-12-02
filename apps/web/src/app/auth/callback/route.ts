import { NextResponse, type NextRequest } from 'next/server';
import { createClient } from '@/lib/supabase/server';

function safeNext(value: string | null) {
  return value && value.startsWith('/') && !value.startsWith('//') && !value.includes('\\') ? value : '/';
}

export async function GET(request: NextRequest) {
  const code = request.nextUrl.searchParams.get('code');
  if (!code) return NextResponse.redirect(new URL('/login?error=callback', request.url));
  const supabase = await createClient();
  if (!supabase) return NextResponse.redirect(new URL('/login?error=configuration', request.url));
  const { error } = await supabase.auth.exchangeCodeForSession(code);
  if (error) {
    const response = NextResponse.redirect(new URL('/login?error=exchange', request.url));
    response.cookies.delete('cf_channel_id');
    return response;
  }
  return NextResponse.redirect(new URL(safeNext(request.nextUrl.searchParams.get('next')), request.url));
}
