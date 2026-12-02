import { redirect } from 'next/navigation';
import { signInWithGoogle, signOut } from '@/lib/auth/actions';
import { createAdminClient } from '@/lib/supabase/admin';
import { createClient } from '@/lib/supabase/server';
import { completeInitialSetup } from './actions';

const errors: Record<string, string> = {
  configuration: 'Configure Supabase, a chave de serviço no ambiente do servidor e BOOTSTRAP_MASTER_EMAIL antes de concluir o setup.',
  identity: 'Entre com a conta Google verificada configurada em BOOTSTRAP_MASTER_EMAIL.',
  name: 'Informe um nome com pelo menos 2 caracteres.',
  database: 'Não foi possível concluir a configuração no banco. Verifique as permissões da chave de serviço no Supabase e tente novamente.',
  'workspace-read': 'O servidor não conseguiu consultar os workspaces. Confira as permissões da chave de serviço no Supabase.',
  'workspace-create': 'O servidor não conseguiu criar o workspace inicial. Confira a migration de permissões de bootstrap no Supabase.',
  'setup-read': 'O servidor não conseguiu consultar o estado da configuração inicial no Supabase.',
  'profile-update': 'O servidor não conseguiu atualizar o perfil do usuário Master. Confira a migration de permissões de bootstrap no Supabase.',
  'setup-complete': 'O banco recusou a conclusão do setup. Confira a função complete_workspace_setup e as migrations aplicadas no Supabase.',
  workspace: 'Há mais de um workspace sem setup concluído. A escolha do workspace precisa ser resolvida pelo operador.',
  complete: 'A configuração já foi concluída. Entre com uma conta autorizada.',
};

export default async function InitialSetupPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error: errorCode } = await searchParams;
  const supabase = await createClient();
  if (!supabase) redirect('/login?error=configuration');
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect('/login');
  const admin = createAdminClient();
  if (!admin || !process.env.BOOTSTRAP_MASTER_EMAIL) return <main className="grid min-h-screen place-items-center px-5"><div className="max-w-xl rounded-2xl border border-amber-200 bg-amber-50 p-6 text-sm text-amber-950">{errors.configuration}</div></main>;
  const { error: schemaError } = await admin.from('workspace_setup').select('workspace_id').limit(1);
  if (schemaError) return <main className="grid min-h-screen place-items-center px-5"><div className="max-w-xl rounded-2xl border border-amber-200 bg-amber-50 p-6 text-sm text-amber-950" role="alert">{errors.database}</div></main>;
  const { data: workspaces } = await admin.from('workspaces').select('id').limit(2);
  if (workspaces?.length === 1) {
    const { data: setup } = await admin.from('workspace_setup').select('setup_completed').eq('workspace_id', workspaces[0].id).maybeSingle();
    if (setup?.setup_completed) redirect('/');
  }
  const isGoogle = user.identities?.some((identity) => identity.provider === 'google');
  const emailMatches = user.email?.toLowerCase() === process.env.BOOTSTRAP_MASTER_EMAIL.trim().toLowerCase();
  const verifiedName = String(user.user_metadata.full_name ?? user.user_metadata.name ?? '').trim();
  return <main className="grid min-h-screen place-items-center bg-slate-50 px-5 py-12"><div className="w-full max-w-lg rounded-2xl border border-slate-200 bg-white p-8 shadow-sm"><p className="text-sm font-semibold text-cyan-800">Content Factory</p><h1 className="mt-2 text-2xl font-bold">Configuração inicial</h1><p className="mt-2 text-sm leading-6 text-slate-600">Configure o primeiro usuário Master. O canal será criado depois, de forma independente.</p>
    {errorCode && errors[errorCode] && <p role="alert" className="mt-5 rounded-lg bg-rose-50 p-3 text-sm text-rose-800">{errors[errorCode]}</p>}
    {!isGoogle ? <><p className="mt-5 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">Autentique com a conta Google autorizada pelo proprietário.</p><form action={signInWithGoogle} className="mt-5"><button className="w-full rounded-lg bg-cyan-800 px-4 py-3 text-sm font-semibold text-white">Entrar com Google</button></form></> : <form action={completeInitialSetup} className="mt-6 space-y-4"><label className="block text-sm font-medium">Nome<input name="fullName" defaultValue={verifiedName} required minLength={2} maxLength={120} className="mt-1.5 w-full rounded-lg border border-slate-300 px-3 py-2.5" /></label><label className="block text-sm font-medium">E-mail Google verificado<input name="email" type="email" defaultValue={user.email ?? ''} required readOnly className="mt-1.5 w-full rounded-lg border border-slate-300 bg-slate-50 px-3 py-2.5" /></label>{!emailMatches && <p className="text-sm text-amber-800">Esta conta não corresponde ao e-mail master configurado no servidor.</p>}<button disabled={!emailMatches} className="w-full rounded-lg bg-cyan-800 px-4 py-3 text-sm font-semibold text-white disabled:opacity-50">Concluir e tornar-se Master</button></form>}
    <form action={signOut} className="mt-5"><button className="text-sm font-medium text-slate-500">Sair da conta</button></form></div></main>;
}
