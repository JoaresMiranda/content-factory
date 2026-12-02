import { redirect } from 'next/navigation';
import { AdminShell } from '@/components/admin';
import { getContentContext } from '@/lib/domains/content';
import { toggleChannelAction } from '@/lib/domains/actions';

export default async function ArchivedChannelsPage() {
  const ctx = await getContentContext();
  if ('error' in ctx) return <AdminShell title="Canais arquivados" description="Histórico preservado em modo de leitura." activePath="/channels/archived"><p role="alert">{ctx.error}</p></AdminShell>;
  if (!ctx.isMaster && ctx.channelRole !== 'channel_admin') redirect('/');
  const { data: channels } = await ctx.supabase.from('channels').select('id,name,archive_reason,archived_at').eq('workspace_id', ctx.workspaceId).eq('status', 'archived').order('archived_at', { ascending: false });
  return <AdminShell title="Canais arquivados" description="Os dados históricos permanecem disponíveis em modo somente leitura." activePath="/channels/archived"><section className="divide-y rounded-2xl border border-slate-200 bg-white">{channels?.length ? channels.map((channel) => <article key={channel.id} className="flex flex-wrap items-center justify-between gap-4 p-5"><div><h2 className="font-semibold">{channel.name}</h2><p className="mt-1 text-sm text-slate-500">Arquivado em {channel.archived_at ? new Date(channel.archived_at).toLocaleDateString('pt-BR') : '—'}{channel.archive_reason ? ` · ${channel.archive_reason}` : ''}</p></div><form action={toggleChannelAction}><input type="hidden" name="id" value={channel.id} /><input type="hidden" name="isActive" value="true" /><button className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold">Restaurar canal</button></form></article>) : <p className="p-6 text-sm text-slate-500">Não há canais arquivados.</p>}</section></AdminShell>;
}
