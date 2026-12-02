import { Activity, BarChart3, Clapperboard, FileCheck2, Lightbulb, ListVideo, Radio } from 'lucide-react';
import { redirect } from 'next/navigation';
import { aggregateLatestMetrics, type AnalyticsSnapshot } from '@content-factory/shared';
import { AdminShell } from '@/components/admin';
import { getContentContext } from '@/lib/domains/content';

function startDate() { const date = new Date(); date.setUTCDate(date.getUTCDate() - 30); return date.toISOString().slice(0, 10); }
const format = (value: number | null | undefined) => value == null ? '—' : new Intl.NumberFormat('pt-BR', { notation: value > 999_999 ? 'compact' : 'standard', maximumFractionDigits: 1 }).format(value);

export default async function DashboardPage() {
  const ctx = await getContentContext();
  if ('error' in ctx) return <AdminShell title="Visão geral" description="Resumo da operação de conteúdo." activePath="/"><p role="status" className="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600">{ctx.error}</p></AdminShell>;
  if (ctx.isMaster && ctx.channels.length === 0) redirect('/channels');
  if (!ctx.channelId) return <AdminShell title="Bem-vindo ao Content Factory" description="Sua administração global está pronta." activePath="/"><section className="max-w-2xl rounded-2xl border border-slate-200 bg-white p-6"><Radio className="text-cyan-800" /><h2 className="mt-3 font-semibold">Comece criando o primeiro canal</h2><p className="mt-2 text-sm text-slate-500">Cada canal terá seus próprios dados, membros e integrações.</p><a href="/channels" className="mt-5 inline-flex rounded-lg bg-cyan-800 px-4 py-2.5 text-sm font-semibold text-white">Configurar canais</a></section></AdminShell>;
  const [topics, pending, rendering, published, snapshots, accounts, channel] = await Promise.all([
    ctx.supabase.from('topics').select('id', { count: 'exact', head: true }).eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId),
    ctx.supabase.from('topics').select('id', { count: 'exact', head: true }).eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId).eq('status', 'pending_approval'),
    ctx.supabase.from('production_jobs').select('id', { count: 'exact', head: true }).eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId).eq('status', 'rendering'),
    ctx.supabase.from('publications').select('id', { count: 'exact', head: true }).eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId).eq('status', 'published'),
    ctx.supabase.from('video_metrics').select('publication_id,captured_on,views,likes,comments,shares,watch_time_minutes,average_view_duration_seconds,average_view_percentage,subscribers_gained').eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId).gte('captured_on', startDate()).order('captured_on', { ascending: true }).limit(5000),
    ctx.supabase.from('platform_accounts').select('id', { count: 'exact', head: true }).eq('workspace_id', ctx.workspaceId).eq('channel_id', ctx.channelId).eq('connection_status', 'connected'),
    ctx.supabase.from('channels').select('name').eq('id', ctx.channelId).maybeSingle(),
  ]);
  const totals = aggregateLatestMetrics((snapshots.data ?? []) as AnalyticsSnapshot[]); const connected = accounts.count ?? 0;
  const metrics = [
    { label: 'Pautas encontradas', value: format(topics.count), detail: 'Neste canal', icon: Lightbulb },
    { label: 'Aguardando aprovação', value: format(pending.count), detail: 'Pautas pendentes de decisão', icon: FileCheck2 },
    { label: 'Vídeos em produção', value: format(rendering.count), detail: 'Renderizações em andamento', icon: Clapperboard },
    { label: 'Publicações realizadas', value: format(published.count), detail: 'Neste canal', icon: ListVideo },
  ];
  return <AdminShell title={`Olá, ${ctx.user.user_metadata?.full_name?.split(' ')[0] ?? 'criador'}`} description={`Resumo de conteúdo para ${channel.data?.name ?? 'o canal ativo'}.`} activePath="/"><section aria-label="Indicadores" className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{metrics.map(({ label, value, detail, icon: Icon }) => <article key={label} className="rounded-2xl border border-slate-200 bg-white p-5"><div className="flex items-start justify-between"><span className="text-sm text-slate-500">{label}</span><span className="rounded-lg bg-cyan-50 p-2 text-cyan-800"><Icon size={17} /></span></div><p className="mt-5 text-3xl font-bold">{value}</p><p className="mt-1 text-xs text-slate-400">{detail}</p></article>)}</section>
    <section className="mt-6 grid gap-6 xl:grid-cols-[1.55fr_1fr]"><article className="rounded-2xl border border-slate-200 bg-white p-6"><div className="flex items-center justify-between"><div><h2 className="font-semibold">Desempenho do canal</h2><p className="mt-1 text-sm text-slate-500">Métricas mais recentes dos últimos 30 dias</p></div><BarChart3 className="text-cyan-700" /></div>{totals.videos ? <div className="mt-8 grid grid-cols-2 gap-4 rounded-xl bg-slate-50 p-5"><p>Visualizações <strong className="block text-2xl">{format(totals.views)}</strong></p><p>Curtidas <strong className="block text-2xl">{format(totals.likes)}</strong></p><p>Retenção média <strong className="block text-2xl">{totals.averageViewPercentage === null ? '—' : `${totals.averageViewPercentage.toLocaleString('pt-BR', { maximumFractionDigits: 1 })}%`}</strong></p><a href="/analytics" className="self-end text-sm font-semibold text-cyan-800">Ver Analytics</a></div> : <div className="mt-8 rounded-xl border border-dashed p-8 text-center text-sm text-slate-500">Ainda não há métricas para este canal.</div>}</article><article className="rounded-2xl border border-slate-200 bg-white p-6"><div className="flex items-center gap-2"><Activity size={18} className="text-cyan-700" /><h2 className="font-semibold">Próximos passos</h2></div><p className="mt-4 text-sm text-slate-500">{connected ? `${connected} conta(s) de publicação conectada(s).` : 'Conecte uma conta de publicação nas configurações do canal.'}</p><a href="/settings" className="mt-4 inline-flex text-sm font-semibold text-cyan-800">Abrir configurações</a></article></section></AdminShell>;
}
