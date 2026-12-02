'use server';

import { redirect } from 'next/navigation';
import { createAdminClient } from '@/lib/supabase/admin';
import { createClient } from '@/lib/supabase/server';

export async function completeInitialSetup(formData: FormData) {
  const supabase = await createClient();
  const admin = createAdminClient();
  const expectedEmail = process.env.BOOTSTRAP_MASTER_EMAIL?.trim().toLowerCase();
  if (!supabase || !admin || !expectedEmail) redirect('/setup?error=configuration');
  const { data: { user } } = await supabase.auth.getUser();
  const googleIdentity = user?.identities?.some((identity) => identity.provider === 'google');
  const requestedEmail = String(formData.get('email') ?? '').trim().toLowerCase();
  const fullName = String(formData.get('fullName') ?? '').trim().slice(0, 120);
  if (!user || !googleIdentity || !user.email_confirmed_at || user.email?.toLowerCase() !== expectedEmail || requestedEmail !== expectedEmail) {
    redirect('/setup?error=identity');
  }
  if (fullName.length < 2) redirect('/setup?error=name');

  const { data: existingWorkspaces, error: workspaceReadError } = await admin.from('workspaces').select('id').limit(2);
  if (workspaceReadError) redirect('/setup?error=workspace-read');
  let workspaceId = existingWorkspaces?.[0]?.id;
  if ((existingWorkspaces?.length ?? 0) > 1) redirect('/setup?error=workspace');
  if (!workspaceId) {
    const { data: workspace, error } = await admin.from('workspaces').insert({ name: 'Content Factory' }).select('id').single();
    if (error || !workspace) redirect('/setup?error=workspace-create');
    workspaceId = workspace.id;
  }
  const { data: existingSetup, error: setupReadError } = await admin.from('workspace_setup').select('setup_completed').eq('workspace_id', workspaceId).maybeSingle();
  if (setupReadError) redirect('/setup?error=setup-read');
  if (existingSetup?.setup_completed) redirect('/');

  const { error: profileError } = await admin.from('profiles').update({ full_name: fullName, display_name: fullName }).eq('id', user.id);
  if (profileError) redirect('/setup?error=profile-update');
  const { error } = await admin.rpc('complete_workspace_setup', {
    p_workspace_id: workspaceId,
    p_master_user_id: user.id,
    p_expected_email: expectedEmail,
  });
  if (error) redirect(`/setup?error=${encodeURIComponent(error.message.includes('already complete') ? 'complete' : 'setup-complete')}`);
  redirect('/channels?success=master');
}
