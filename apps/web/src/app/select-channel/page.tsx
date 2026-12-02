import { redirect } from 'next/navigation';
import { selectChannelAction, signOut } from '@/lib/auth/actions';
import { createClient } from '@/lib/supabase/server';

export default async function SelectChannelPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const query = await searchParams;
  const supabase = await createClient();
  if (!supabase) redirect('/login?error=configuration');
  const [{ data: { user } }, { data: channels }] = await Promise.all([
    supabase.auth.getUser(),
    supabase.from('channels').select('id,name,niche,status').order('name'),
  ]);
  if (!user) redirect('/login');
  if (!channels?.length) redirect('/');
  return <main className="grid min-h-screen place-items-center bg-slate-50 px-5 py-12"><div className="w-full max-w-xl rounded-2xl border border-slate-200 bg-white p-8 shadow-sm"><p className="text-sm font-semibold text-cyan-800">Content Factory</p><h1 className="mt-2 text-2xl font-bold">Escolha um canal</h1><p className="mt-2 text-sm text-slate-500">Você só verá canais para os quais sua conta está autorizada.</p>
    {query.error && <p role="alert" className="mt-5 rounded-lg bg-rose-50 p-3 text-sm text-rose-800">Não foi possível selecionar esse canal. Escolha um canal autorizado.</p>}
    <div className="mt-6 space-y-3">{channels.map((channel) => <form key={channel.id} action={selectChannelAction} className="flex items-center justify-between gap-4 rounded-xl border border-slate-200 p-4"><input type="hidden" name="channelId" value={channel.id} /><div><p className="font-semibold">{channel.name}</p><p className="mt-1 text-sm text-slate-500">{channel.niche || 'Canal de conteúdo'} · {channel.status === 'archived' ? 'Arquivado · somente leitura' : 'Ativo'}</p></div><button className="shrink-0 rounded-lg bg-cyan-800 px-4 py-2 text-sm font-semibold text-white">Abrir</button></form>)}</div>
    <form action={signOut} className="mt-7"><button className="text-sm font-medium text-slate-500">Sair da conta</button></form></div></main>;
}
