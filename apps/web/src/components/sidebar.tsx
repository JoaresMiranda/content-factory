import { Anchor, BarChart3, BookOpenText, Clapperboard, FileText, FolderOpen, LayoutDashboard, Search, Send, Settings, Radio } from 'lucide-react';
import { signOut } from '@/lib/auth/actions';
import { selectChannelAction } from '@/lib/auth/actions';

const navigation = [
  { label: 'Dashboard', icon: LayoutDashboard, href: '/' },
  { label: 'Canais', icon: Radio, href: '/channels' },
  { label: 'Canais arquivados', icon: Radio, href: '/channels/archived' },
  { label: 'Usuários', icon: Settings, href: '/users' },
  { label: 'Pesquisa', icon: Search, href: '/research' },
  { label: 'Pesquisa e fontes', icon: Search, href: '/sources' },
  { label: 'Pautas', icon: BookOpenText, href: '/topics' },
  { label: 'Roteiros', icon: FileText, href: '/scripts' },
  { label: 'Produções', icon: Clapperboard, href: '/productions' },
  { label: 'Publicações', icon: Send, href: '/publications' },
  { label: 'Analytics', icon: BarChart3, href: '/analytics' },
  { label: 'Biblioteca de mídia', icon: FolderOpen, href: '/media' },
  { label: 'Configurações', icon: Settings, href: '/settings' },
];

export function Sidebar({ activePath = '/', channels = [], currentChannelId, isMaster = false }: { activePath?: string; channels?: { id: string; name: string; status: string }[]; currentChannelId?: string | null; isMaster?: boolean }) {
  return <aside className="hidden min-h-screen w-64 shrink-0 flex-col border-r border-slate-200 bg-white px-4 py-6 md:flex">
    <div className="mb-9 flex items-center gap-3 px-2">
      <div className="grid size-10 place-items-center rounded-xl bg-cyan-700 text-white"><Anchor size={21} /></div>
      <div><p className="font-bold tracking-tight">Content Factory</p><p className="text-xs text-slate-500">Estúdio de conteúdo</p></div>
    </div>
    <p className="mb-3 px-3 text-[11px] font-semibold uppercase tracking-[0.16em] text-slate-400">Content Factory</p>
    <nav className="flex-1 space-y-1">{navigation.filter(({ href }) => href !== '/users' || isMaster).map(({ label, icon: Icon, href }) => href ? <a key={label} href={href} aria-current={activePath === href ? 'page' : undefined} className={`flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm ${activePath === href ? 'bg-cyan-50 font-semibold text-cyan-800' : 'text-slate-600 hover:bg-slate-50'}`}><Icon size={17} strokeWidth={1.8} />{label}</a> : <span key={label} aria-disabled="true" title="Disponível em sprint futura" className="flex cursor-not-allowed items-center gap-3 rounded-lg px-3 py-2.5 text-sm text-slate-400"><Icon size={17} strokeWidth={1.8} />{label}</span>)}</nav>
    <div className="rounded-xl bg-slate-50 p-3">{channels.length > 0 && <form action={selectChannelAction} className="space-y-2"><label className="block text-xs font-medium text-slate-600" htmlFor="active-channel">Canal ativo</label><select id="active-channel" name="channelId" defaultValue={currentChannelId ?? ''} className="w-full rounded-lg border border-slate-200 bg-white px-2 py-2 text-xs" aria-label="Selecionar canal">{channels.map((channel) => <option key={channel.id} value={channel.id}>{channel.name}{channel.status === 'archived' ? ' · Arquivado' : ''}</option>)}</select><button className="w-full rounded-lg bg-white px-2 py-1.5 text-xs font-semibold text-cyan-800">Abrir canal</button></form>}{channels.length === 0 && <p className="text-xs text-slate-500">Nenhum canal disponível.</p>}<form action={signOut}><button className="mt-3 text-xs font-medium text-slate-500 hover:text-slate-800">Sair da conta</button></form></div>
  </aside>;
}
