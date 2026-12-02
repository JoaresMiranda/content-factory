import { redirect } from 'next/navigation';
import { AdminShell, Notice } from '@/components/admin';
import { ConfirmActionForm } from '@/components/confirm-action-form';
import { getContentContext } from '@/lib/domains/content';
import { createAdminClient } from '@/lib/supabase/admin';
import { InvitationForm } from './invitation-form';
import { removeUserAction, revokeInvitationAction, transferMasterAction, updateUserChannelsAction } from './actions';

type SearchParams = Promise<{ error?: string; success?: string }>;

export default async function UsersPage({ searchParams }: { searchParams: SearchParams }) {
  const ctx = await getContentContext();
  if ('error' in ctx) return <AdminShell title="Usuários" description="Acesso de usuários e convites." activePath="/users"><p role="alert">{ctx.error}</p></AdminShell>;
  if (!ctx.isMaster) redirect('/');
  const params = await searchParams;
  const admin = createAdminClient();
  const channelsResult = await ctx.supabase.from('channels').select('id,name').eq('workspace_id', ctx.workspaceId).eq('status', 'active').order('name');
  const membershipsResult = await admin?.from('channel_members').select('user_id,channel_id,status,role').eq('workspace_id', ctx.workspaceId);
  const setupResult = await admin?.from('workspace_setup').select('master_user_id').eq('workspace_id', ctx.workspaceId).maybeSingle();
  const invitationsResult = await ctx.supabase.from('user_invitations').select('id,email,status,expires_at,created_at').eq('workspace_id', ctx.workspaceId).order('created_at', { ascending: false });
  const channelMembers = membershipsResult?.data ?? [];
  const masterId = setupResult?.data?.master_user_id;
  const userIds = [...new Set([...channelMembers.map((membership) => membership.user_id), ...(masterId ? [masterId] : [])])];
  const profilesResult = userIds.length && admin ? await admin.from('profiles').select('id,full_name,email,status').in('id', userIds) : { data: [], error: null };
  const loadError = !admin || Boolean(channelsResult.error || membershipsResult?.error || setupResult?.error || invitationsResult.error || profilesResult.error);
  const profileById = new Map((profilesResult.data ?? []).map((profile) => [profile.id, profile]));
  const channels = channelsResult.data ?? [];
  const activeChannels = new Map(channels.map((channel) => [channel.id, channel.name]));
  const masterProfile = masterId ? profileById.get(masterId) : undefined;
  const standardUsers = userIds.filter((id) => id !== masterId).map((id) => {
    const profile = profileById.get(id);
    const memberships = channelMembers.filter((membership) => membership.user_id === id);
    return {
      id,
      name: profile?.full_name || profile?.email || 'Usuário',
      email: profile?.email || 'E-mail indisponível',
      active: profile?.status === 'active',
      activeChannelIds: memberships.filter((membership) => membership.status === 'active' && activeChannels.has(membership.channel_id)).map((membership) => membership.channel_id),
      channelNames: memberships.filter((membership) => membership.status === 'active').map((membership) => activeChannels.get(membership.channel_id)).filter((name): name is string => Boolean(name)),
    };
  }).sort((a, b) => a.name.localeCompare(b.name));
  const pendingInvitations = (invitationsResult.data ?? []).filter((invite) => invite.status === 'pending' && new Date(invite.expires_at) > new Date());

  return <AdminShell title="Usuários" description="Gerencie papéis, acesso aos canais e convites deste workspace." activePath="/users">
    <Notice error={params.error ?? (loadError ? 'Não foi possível carregar todos os usuários. Confirme se a migration de administração de usuários está aplicada.' : undefined)} success={params.success} />
    <section className="mb-6 rounded-2xl border border-slate-200 bg-white p-6">
      <h2 className="mb-2 text-xl font-semibold">Convidar usuário padrão</h2>
      <p className="mb-5 text-sm text-slate-500">Usuários padrão podem administrar os canais atribuídos. O convite vale por sete dias e só pode ser aceito pela conta Google informada.</p>
      <InvitationForm channels={channels} />
    </section>

    <section className="mb-6 rounded-2xl border border-slate-200 bg-white p-6">
      <h2 className="text-xl font-semibold">Usuários do workspace</h2>
      <p className="mb-5 mt-1 text-sm text-slate-500">O papel Master administra todo o workspace. Usuários padrão só acessam os canais atribuídos.</p>
      <p className="mb-4 rounded-lg bg-cyan-50 p-3 text-sm text-cyan-900"><span className="font-semibold">Master atual:</span> {masterProfile?.full_name || masterProfile?.email || 'Você'}</p>
      {standardUsers.length === 0 ? <p className="rounded-lg bg-slate-50 p-4 text-sm text-slate-600">Ainda não há outros usuários com acesso. Crie um convite para começar.</p> : <div className="space-y-5">{standardUsers.map((member) => <article key={member.id} className="rounded-xl border border-slate-200 p-4 sm:p-5">
        <div className="flex flex-wrap items-start justify-between gap-3"><div><h3 className="font-semibold">{member.name}</h3><p className="text-sm text-slate-500">{member.email}</p></div><span className={`rounded-full px-3 py-1 text-xs font-semibold ${member.active ? 'bg-emerald-50 text-emerald-800' : 'bg-slate-100 text-slate-600'}`}>{member.active ? 'Usuário padrão' : 'Conta desativada'}</span></div>
        <form action={updateUserChannelsAction} className="mt-4 space-y-3">
          <input type="hidden" name="workspaceId" value={ctx.workspaceId} /><input type="hidden" name="targetUserId" value={member.id} />
          <fieldset className="space-y-2"><legend className="mb-2 text-sm font-medium">Canais autorizados</legend>{channels.length === 0 ? <p className="text-sm text-slate-500">Crie um canal antes de atribuir acesso.</p> : channels.map((channel) => <label key={channel.id} className="flex items-center gap-2 text-sm"><input type="checkbox" name="channelId" value={channel.id} defaultChecked={member.activeChannelIds.includes(channel.id)} className="size-4 accent-cyan-800" />{channel.name}</label>)}</fieldset>
          <button className="rounded-lg bg-cyan-800 px-3 py-2 text-sm font-semibold text-white hover:bg-cyan-900">Salvar canais</button>
        </form>
        <details className="mt-4 rounded-lg bg-slate-50 p-3"><summary className="cursor-pointer text-sm font-semibold text-slate-700">Alterar papel ou remover acesso</summary>
          <div className="mt-3 space-y-4">
            <ConfirmActionForm action={transferMasterAction} message={`Transferir o papel Master para ${member.email}? Você deixará de ser Master.`} fields={{ workspaceId: ctx.workspaceId, targetUserId: member.id }}>
              <p className="mb-2 text-sm text-slate-600">Ao transferir, sua conta atual se tornará usuário padrão. Selecione os canais que ela poderá administrar:</p>
              <fieldset className="mb-3 space-y-2"><legend className="sr-only">Canais que o master atual manterá</legend>{channels.map((channel) => <label key={channel.id} className="flex items-center gap-2 text-sm"><input type="checkbox" name="formerMasterChannelId" value={channel.id} className="size-4 accent-cyan-800" />{channel.name}</label>)}</fieldset>
              <button className="rounded-lg border border-amber-300 px-3 py-2 text-sm font-semibold text-amber-900 hover:bg-amber-50">Tornar Master</button>
            </ConfirmActionForm>
            <ConfirmActionForm action={removeUserAction} message={`Remover o acesso de ${member.email} a este workspace? O histórico será mantido.`} fields={{ workspaceId: ctx.workspaceId, targetUserId: member.id }}>
              <p className="mb-2 text-xs text-slate-500">A remoção suspende os acessos deste workspace e mantém o histórico. A conta Google não será excluída.</p>
              <button className="rounded-lg border border-rose-200 px-3 py-2 text-sm font-semibold text-rose-700 hover:bg-rose-50">Excluir acesso deste workspace</button>
            </ConfirmActionForm>
          </div>
        </details>
      </article>)}</div>}
    </section>

    <section className="rounded-2xl border border-slate-200 bg-white p-6">
      <h2 className="text-xl font-semibold">Convites pendentes</h2>
      {pendingInvitations.length === 0 ? <p className="mt-3 text-sm text-slate-500">Não há convites pendentes.</p> : <ul className="mt-4 divide-y divide-slate-100">{pendingInvitations.map((invite) => <li key={invite.id} className="flex flex-wrap items-center justify-between gap-3 py-3"><div><p className="font-medium">{invite.email}</p><p className="text-xs text-slate-500">Expira em {new Date(invite.expires_at).toLocaleDateString('pt-BR')}</p></div><ConfirmActionForm action={revokeInvitationAction} message={`Revogar o convite de ${invite.email}?`} fields={{ workspaceId: ctx.workspaceId, invitationId: invite.id }}><button className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-50">Revogar convite</button></ConfirmActionForm></li>)}</ul>}
    </section>
  </AdminShell>;
}
