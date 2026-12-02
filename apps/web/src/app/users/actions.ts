'use server';

import { createHash, randomBytes } from 'node:crypto';
import { createAdminClient } from '@/lib/supabase/admin';
import { createClient } from '@/lib/supabase/server';
import { getAppOrigin } from '@/lib/auth/origin';
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';

export type InvitationResult = { message: string; link?: string };

async function getMasterContext(workspaceId: string) {
  const supabase = await createClient();
  const admin = createAdminClient();
  if (!supabase || !admin) throw new Error('Supabase não está configurado neste ambiente.');
  const { data: { user } } = await supabase.auth.getUser();
  if (!user?.email || !user.identities?.some((identity) => identity.provider === 'google')) throw new Error('Entre com Google para continuar.');
  const { data: setup, error } = await admin.from('workspace_setup').select('workspace_id').eq('workspace_id', workspaceId).eq('master_user_id', user.id).eq('setup_completed', true).maybeSingle();
  if (error || !setup) throw new Error('Somente o master deste workspace pode administrar usuários.');
  return { admin, user, workspaceId };
}

function readRequired(formData: FormData, name: string) {
  const value = String(formData.get(name) ?? '').trim();
  if (!value) throw new Error('Dados incompletos. Atualize a página e tente novamente.');
  return value;
}

export async function updateUserChannelsAction(formData: FormData) {
  try {
    const { admin, user, workspaceId } = await getMasterContext(readRequired(formData, 'workspaceId'));
    const targetUserId = readRequired(formData, 'targetUserId');
    const channelIds = [...new Set(formData.getAll('channelId').map(String))];
    const { error } = await admin.rpc('update_workspace_user_channels', {
      p_workspace_id: workspaceId, p_actor_user_id: user.id, p_target_user_id: targetUserId, p_channel_ids: channelIds,
    });
    if (error) throw new Error('Não foi possível atualizar os canais deste usuário.');
  } catch (error) {
    redirect(`/users?error=${encodeURIComponent(error instanceof Error ? error.message : 'Falha ao atualizar usuário.')}`);
  }
  revalidatePath('/users');
  redirect('/users?success=Canais%20do%20usu%C3%A1rio%20atualizados.');
}

export async function transferMasterAction(formData: FormData) {
  try {
    const { admin, user, workspaceId } = await getMasterContext(readRequired(formData, 'workspaceId'));
    const targetUserId = readRequired(formData, 'targetUserId');
    const formerMasterChannelIds = [...new Set(formData.getAll('formerMasterChannelId').map(String))];
    const { error } = await admin.rpc('transfer_workspace_master', {
      p_workspace_id: workspaceId, p_actor_user_id: user.id, p_target_user_id: targetUserId, p_former_master_channel_ids: formerMasterChannelIds,
    });
    if (error) throw new Error('Não foi possível transferir o papel Master.');
  } catch (error) {
    redirect(`/users?error=${encodeURIComponent(error instanceof Error ? error.message : 'Falha ao transferir papel.')}`);
  }
  revalidatePath('/users');
  redirect('/users?success=Papel%20Master%20transferido.');
}

export async function removeUserAction(formData: FormData) {
  try {
    const { admin, user, workspaceId } = await getMasterContext(readRequired(formData, 'workspaceId'));
    const targetUserId = readRequired(formData, 'targetUserId');
    const { error } = await admin.rpc('remove_workspace_user', { p_workspace_id: workspaceId, p_actor_user_id: user.id, p_target_user_id: targetUserId });
    if (error) throw new Error('Não foi possível remover o acesso deste usuário.');
  } catch (error) {
    redirect(`/users?error=${encodeURIComponent(error instanceof Error ? error.message : 'Falha ao remover usuário.')}`);
  }
  revalidatePath('/users');
  redirect('/users?success=Acesso%20do%20usu%C3%A1rio%20removido%20deste%20workspace.');
}

export async function revokeInvitationAction(formData: FormData) {
  try {
    const { admin, user, workspaceId } = await getMasterContext(readRequired(formData, 'workspaceId'));
    const invitationId = readRequired(formData, 'invitationId');
    const { error } = await admin.rpc('revoke_workspace_invitation', { p_workspace_id: workspaceId, p_actor_user_id: user.id, p_invitation_id: invitationId });
    if (error) throw new Error('Não foi possível revogar o convite.');
  } catch (error) {
    redirect(`/users?error=${encodeURIComponent(error instanceof Error ? error.message : 'Falha ao revogar convite.')}`);
  }
  revalidatePath('/users');
  redirect('/users?success=Convite%20revogado.');
}

export async function createInvitationAction(_previous: InvitationResult, formData: FormData): Promise<InvitationResult> {
  const email = String(formData.get('email') ?? '').trim().toLowerCase();
  const channelIds = [...new Set(formData.getAll('channelId').map(String))];
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !channelIds.length) {
    return { message: 'Informe um e-mail válido e selecione ao menos um canal.' };
  }
  const origin = getAppOrigin();
  if (!origin) return { message: 'Defina NEXT_PUBLIC_SITE_URL no ambiente de produção antes de criar convites.' };
  const supabase = await createClient(); const admin = createAdminClient();
  if (!supabase || !admin) return { message: 'Supabase não está configurado neste ambiente.' };
  const { data: { user } } = await supabase.auth.getUser();
  if (!user?.email || !user.identities?.some((identity) => identity.provider === 'google')) return { message: 'Entre com Google para continuar.' };
  const { data: setups } = await supabase.from('workspace_setup').select('workspace_id').eq('master_user_id', user.id).eq('setup_completed', true);
  if (!setups?.length) return { message: 'Somente o master pode convidar usuários.' };
  const { data: visibleChannels } = await supabase.from('channels').select('id,workspace_id,name').in('id', channelIds);
  if (!visibleChannels || visibleChannels.length !== channelIds.length) return { message: 'Um ou mais canais não estão disponíveis para sua conta.' };
  const workspaceId = visibleChannels[0]?.workspace_id;
  if (!workspaceId || visibleChannels.some((channel) => channel.workspace_id !== workspaceId)) return { message: 'Selecione canais do mesmo workspace.' };
  if (!setups.some((setup) => setup.workspace_id === workspaceId)) return { message: 'Somente o master deste workspace pode convidar usuários.' };
  const token = randomBytes(32).toString('base64url');
  const tokenHash = createHash('sha256').update(token).digest('hex');
  const { data: oldInvites } = await admin.from('user_invitations').select('id').eq('workspace_id', workspaceId).eq('email', email).eq('status', 'pending');
  for (const invite of oldInvites ?? []) await admin.from('user_invitations').update({ status: 'revoked', updated_at: new Date().toISOString() }).eq('id', invite.id);
  const { data: invitation, error } = await admin.from('user_invitations').insert({ workspace_id: workspaceId, email, invited_by: user.id, token_hash: tokenHash, expires_at: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString() }).select('id').single();
  if (error || !invitation) return { message: 'Não foi possível criar o convite.' };
  const { error: linksError } = await admin.from('invitation_channels').insert(visibleChannels.map((channel) => ({ invitation_id: invitation.id, workspace_id: workspaceId, channel_id: channel.id, role: 'channel_admin' as const })));
  if (linksError) {
    await admin.from('user_invitations').update({ status: 'revoked' }).eq('id', invitation.id);
    return { message: 'Não foi possível vincular os canais ao convite.' };
  }
  await admin.from('audit_logs').insert({ workspace_id: workspaceId, actor_user_id: user.id, action: 'invitation.created', resource_type: 'invitation', resource_id: invitation.id, result: 'success', context: { email, channelIds, role: 'channel_admin' } });
  return { message: 'Convite criado. Copie e envie este link; ele expira em 7 dias.', link: `${origin}/invite?token=${token}` };
}
