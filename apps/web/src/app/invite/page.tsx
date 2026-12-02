import { redirect } from 'next/navigation';
import { signInWithGoogle } from '@/lib/auth/actions';
import { createClient } from '@/lib/supabase/server';

export default async function InvitationPage({ searchParams }: { searchParams: Promise<{ token?: string }> }) {
  const { token } = await searchParams;
  if (!token || !/^[A-Za-z0-9_-]{32,128}$/.test(token)) return <main className="grid min-h-screen place-items-center p-6"><p className="rounded-xl border p-6">Este convite é inválido ou está incompleto. Solicite um novo convite ao administrador.</p></main>;
  const supabase = await createClient();
  const { data: { user } } = supabase ? await supabase.auth.getUser() : { data: { user: null } };
  if (user) redirect(`/invite/accept?token=${encodeURIComponent(token)}`);
  const next = `/invite/accept?token=${encodeURIComponent(token)}`;
  return <main className="grid min-h-screen place-items-center bg-slate-50 p-6"><section className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-8"><p className="text-sm font-semibold text-cyan-800">Content Factory</p><h1 className="mt-2 text-2xl font-bold">Convite para acessar canais</h1><p className="mt-3 text-sm text-slate-600">Entre com a conta Google correspondente ao endereço convidado para ativar o acesso.</p><form className="mt-6" action={signInWithGoogle}><input type="hidden" name="next" value={next} /><button className="w-full rounded-lg bg-cyan-800 px-4 py-3 text-sm font-semibold text-white">Continuar com Google</button></form></section></main>;
}
