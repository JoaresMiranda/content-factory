import { signInWithGoogle } from '@/lib/auth/actions';
import { getSupabasePublicEnv } from '@/lib/supabase/env';

const messages: Record<string, string> = {
  google: 'Não foi possível concluir o acesso com Google. Tente novamente.',
  configuration: 'O Supabase ainda não está configurado neste ambiente.',
};

export default async function LoginPage({ searchParams }: { searchParams: Promise<{ error?: string; next?: string }> }) {
  const { error, next } = await searchParams;
  const configured = Boolean(getSupabasePublicEnv());
  return <main className="grid min-h-screen place-items-center px-5 py-12"><div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-8 shadow-sm"><div className="mb-7"><p className="text-sm font-semibold text-cyan-800">Content Factory</p><h1 className="mt-2 text-2xl font-bold">Acesse sua conta</h1><p className="mt-2 text-sm text-slate-500">Entre com a conta Google autorizada para sua equipe.</p></div>
    {!configured && <p role="status" className="mb-5 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">Configure NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY para habilitar o login.</p>}
    {error && messages[error] && <p role="alert" className="mb-5 rounded-lg bg-rose-50 p-3 text-sm text-rose-800">{messages[error]}</p>}
    <form action={signInWithGoogle}>{next && <input type="hidden" name="next" value={next} />}<button disabled={!configured} className="w-full rounded-lg bg-cyan-800 px-4 py-3 text-sm font-semibold text-white hover:bg-cyan-900 disabled:cursor-not-allowed disabled:opacity-50">Entrar com Google</button></form>
    <p className="mt-5 text-xs leading-relaxed text-slate-400">Somente usuários convidados ou autorizados pelo administrador podem acessar os canais.</p></div></main>;
}
