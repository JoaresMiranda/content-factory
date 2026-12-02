'use client';

import { useActionState } from 'react';
import { createInvitationAction, type InvitationResult } from './actions';

const initial: InvitationResult = { message: '' };

export function InvitationForm({ channels }: { channels: { id: string; name: string }[] }) {
  const [state, action, pending] = useActionState(createInvitationAction, initial);
  return <form action={action} className="space-y-4">
    <label className="block text-sm font-medium">E-mail Google<input name="email" type="email" required autoComplete="email" className="mt-1 block w-full rounded-lg border border-slate-300 px-3 py-2" /></label>
    <p className="rounded-lg bg-slate-50 p-3 text-sm text-slate-600">Papel: usuário padrão — poderá administrar todos os canais selecionados.</p>
    <fieldset className="space-y-2"><legend className="text-sm font-medium">Canais autorizados</legend>{channels.map((channel) => <label key={channel.id} className="flex items-center gap-2 text-sm"><input type="checkbox" name="channelId" value={channel.id} />{channel.name}</label>)}</fieldset>
    <button disabled={pending || !channels.length} className="rounded-lg bg-cyan-800 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50">{pending ? 'Criando convite…' : 'Criar convite'}</button>
    {state.message && <p role="status" className="text-sm text-slate-700">{state.message}</p>}
    {state.link && <label className="block text-sm font-medium">Link de uso único<input readOnly value={state.link} onFocus={(event) => event.currentTarget.select()} className="mt-1 block w-full rounded-lg border border-slate-300 bg-slate-50 px-3 py-2 font-mono text-xs" /></label>}
  </form>;
}
