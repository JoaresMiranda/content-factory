'use server';

import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { cookies } from 'next/headers';
import { createClient } from '@/lib/supabase/server';
import { getAppOrigin } from './origin';

export async function signInWithGoogle(formData?: FormData) {
  const supabase = await createClient();
  if (!supabase) redirect('/login?error=configuration');
  const origin = getAppOrigin();
  if (!origin) redirect('/login?error=site_url');
  const next = String(formData?.get('next') ?? '/');
  const safeNext = next.startsWith('/') && !next.startsWith('//') && !next.includes('\\') ? next : '/';
  const callback = new URL('/auth/callback', origin);
  callback.searchParams.set('next', safeNext);
  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: 'google',
    options: { redirectTo: callback.toString(), scopes: 'openid email profile' },
  });
  if (error || !data.url) redirect('/login?error=google');
  redirect(data.url);
}

export async function signOut() {
  const supabase = await createClient();
  if (supabase) await supabase.auth.signOut();
  const cookieStore = await cookies();
  cookieStore.delete('cf_channel_id');
  revalidatePath('/', 'layout');
  redirect('/login');
}

export async function selectChannelAction(formData: FormData) {
  const channelId = String(formData.get('channelId') ?? '');
  if (!/^[0-9a-f-]{36}$/i.test(channelId)) redirect('/select-channel?error=invalid');
  const supabase = await createClient();
  if (!supabase) redirect('/login?error=configuration');
  const { data: channel, error } = await supabase.from('channels').select('id').eq('id', channelId).maybeSingle();
  if (error || !channel) redirect('/select-channel?error=unauthorized');
  const cookieStore = await cookies();
  cookieStore.set('cf_channel_id', channel.id, { httpOnly: true, secure: process.env.NODE_ENV === 'production', sameSite: 'lax', path: '/', maxAge: 60 * 60 * 24 * 30 });
  revalidatePath('/', 'layout');
  redirect('/');
}
