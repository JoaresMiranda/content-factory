'use server';

import { createHash, randomBytes } from 'node:crypto';
import { createAdminClient } from '@/lib/supabase/admin';
import { createClient } from '@/lib/supabase/server';

export type InvitationResult = { message: string; link?: string };

export async function createInvitationAction(_previous: InvitationResult, formData: FormData): Promise<InvitationResult> {
  const email = String(formData.get('email') ?? '').trim().toLowerCase();
  const role = String(formData.get('role') ?? 'viewer');
  const channelIds = [...new Set(formData.getAll('channelId').map(String))];
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !channelIds.length || !['channel_admin', 'editor', 'viewer'].includes(role)) {
    return { message: 'Informe um e-mail válido, um papel e ao menos um canal.' };
  }
  const supabase = await createClient(); const admin = createAdminClient();
  if (!supabase || !admin) return { message: 'Supabase não está configurado neste ambiente.' };
  const { data: { user } } = await supabase.auth.getUser();
  if (!user?.email || !user.identities?.some((identity) => identity.provider === 'google')) return { message: 'Entre com Google para continuar.' };
  const [{ data: visibleChannels }, { data: setups }] = await Promise.all([
    supabase.from('channels').select('id,workspace_id,name').in('id', channelIds),
    supabase.from('workspace_setup').select('workspace_id').eq('master_user_id', user.id).eq('setup_completed', true),
  ]);
  if (!visibleChannels || visibleChannels.length !== channelIds.length) return { message: 'Um ou mais canais não estão disponíveis para sua conta.' };
  const workspaceId = visibleChannels[0]?.workspace_id;
  if (!workspaceId || visibleChannels.some((channel) => channel.workspace_id !== workspaceId)) return { message: 'Selecione canais do mesmo workspace.' };
  const isMaster = (setups ?? []).some((setup) => setup.workspace_id === workspaceId);
  if (!isMaster && role === 'channel_admin') return { message: 'Somente o master pode conceder papel de administrador de canal.' };
  if (!isMaster) {
    const { data: memberships } = await supabase.from('channel_members').select('channel_id,role').eq('user_id', user.id).eq('status', 'active').in('channel_id', channelIds);
    if (!memberships || memberships.length !== channelIds.length || memberships.some((membership) => membership.role !== 'channel_admin')) return { message: 'Você precisa ser administrador de todos os canais selecionados.' };
  }
  const token = randomBytes(32).toString('base64url');
  const tokenHash = createHash('sha256').update(token).digest('hex');
  const { data: oldInvites } = await admin.from('user_invitations').select('id').eq('workspace_id', workspaceId).eq('email', email).eq('status', 'pending');
  for (const invite of oldInvites ?? []) await admin.from('user_invitations').update({ status: 'revoked', updated_at: new Date().toISOString() }).eq('id', invite.id);
  const { data: invitation, error } = await admin.from('user_invitations').insert({ workspace_id: workspaceId, email, invited_by: user.id, token_hash: tokenHash, expires_at: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString() }).select('id').single();
  if (error || !invitation) return { message: 'Não foi possível criar o convite.' };
  const { error: linksError } = await admin.from('invitation_channels').insert(visibleChannels.map((channel) => ({ invitation_id: invitation.id, workspace_id: workspaceId, channel_id: channel.id, role: role as 'channel_admin' | 'editor' | 'viewer' })));
  if (linksError) {
    await admin.from('user_invitations').update({ status: 'revoked' }).eq('id', invitation.id);
    return { message: 'Não foi possível vincular os canais ao convite.' };
  }
  await admin.from('audit_logs').insert({ workspace_id: workspaceId, actor_user_id: user.id, action: 'invitation.created', resource_type: 'invitation', resource_id: invitation.id, result: 'success', context: { email, channelIds, role } });
  const origin = process.env.NEXT_PUBLIC_SITE_URL ?? 'http://localhost:3000';
  return { message: 'Convite criado. Copie e envie este link; ele expira em 7 dias.', link: `${origin}/invite?token=${token}` };
}
