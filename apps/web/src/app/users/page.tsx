import { redirect } from 'next/navigation';
import { AdminShell } from '@/components/admin';
import { getContentContext } from '@/lib/domains/content';
import { InvitationForm } from './invitation-form';

export default async function UsersPage() {
  const ctx = await getContentContext();
  if ('error' in ctx) return <AdminShell title="Usuários" description="Convites e acesso aos canais." activePath="/users"><p role="alert">{ctx.error}</p></AdminShell>;
  if (!ctx.isMaster) redirect('/');
  const { data: channels } = await ctx.supabase.from('channels').select('id,name').eq('workspace_id', ctx.workspaceId).eq('status', 'active').order('name');
  return <AdminShell title="Usuários" description="Convide usuários padrão e atribua os canais que poderão administrar." activePath="/users"><section className="max-w-2xl rounded-2xl border border-slate-200 bg-white p-6"><h2 className="mb-2 font-semibold">Convidar usuário padrão</h2><p className="mb-5 text-sm text-slate-500">Usuários padrão podem administrar os canais atribuídos. O convite vale por sete dias e só pode ser aceito pela conta Google informada.</p><InvitationForm channels={channels ?? []} /></section></AdminShell>;
}
