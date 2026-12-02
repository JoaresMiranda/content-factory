-- Workspace-scoped user administration. Mutations are server-only RPCs;
-- each call independently verifies the current master before changing access.

create or replace function public.update_workspace_user_channels(
  p_workspace_id uuid,
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_channel_ids uuid[]
) returns void
language plpgsql security definer set search_path = '' as $$
declare v_channels uuid[] := coalesce(p_channel_ids, '{}'::uuid[]);
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if p_actor_user_id = p_target_user_id then raise exception 'Cannot edit master memberships as a standard user'; end if;
  if not exists (
    select 1 from public.workspace_setup s join public.profiles p on p.id = s.master_user_id
    where s.workspace_id = p_workspace_id and s.master_user_id = p_actor_user_id
      and s.setup_completed and p.status = 'active'
  ) then raise exception 'Only the active workspace master may manage users'; end if;
  if not exists (select 1 from public.profiles p where p.id = p_target_user_id and p.status = 'active')
    or not exists (select 1 from public.channel_members m where m.workspace_id = p_workspace_id and m.user_id = p_target_user_id) then
    raise exception 'Workspace user not found';
  end if;
  if cardinality(v_channels) <> (select count(distinct x) from unnest(v_channels) x) then raise exception 'Duplicate channel IDs'; end if;
  if cardinality(v_channels) <> (
    select count(*) from public.channels c where c.workspace_id = p_workspace_id and c.status = 'active' and c.id = any(v_channels)
  ) then raise exception 'One or more channels are unavailable'; end if;

  update public.channel_members m set status = 'suspended', updated_at = now()
  where m.workspace_id = p_workspace_id and m.user_id = p_target_user_id and m.status <> 'suspended'
    and not (m.channel_id = any(v_channels));
  insert into public.channel_members(workspace_id, channel_id, user_id, role, status, invited_by, accepted_at, updated_at)
  select p_workspace_id, c.id, p_target_user_id, 'channel_admin'::public.channel_member_role,
    'active'::public.channel_member_status, p_actor_user_id, now(), now()
  from public.channels c where c.workspace_id = p_workspace_id and c.status = 'active' and c.id = any(v_channels)
  on conflict (channel_id, user_id) do update set status = 'active', role = 'channel_admin'::public.channel_member_role,
    invited_by = p_actor_user_id, accepted_at = coalesce(public.channel_members.accepted_at, now()), updated_at = now();

  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result, context)
  values (p_workspace_id, p_actor_user_id, 'member.channels_updated', 'profile', p_target_user_id::text, 'success',
    jsonb_build_object('channel_ids', to_jsonb(v_channels)));
end;
$$;

create or replace function public.transfer_workspace_master(
  p_workspace_id uuid,
  p_actor_user_id uuid,
  p_target_user_id uuid,
  p_former_master_channel_ids uuid[]
) returns void
language plpgsql security definer set search_path = '' as $$
declare v_channels uuid[] := coalesce(p_former_master_channel_ids, '{}'::uuid[]);
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if p_actor_user_id = p_target_user_id then raise exception 'Choose a different master'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text, 0));
  perform 1 from public.workspace_setup s where s.workspace_id = p_workspace_id for update;
  if not exists (
    select 1 from public.workspace_setup s join public.profiles p on p.id = s.master_user_id
    where s.workspace_id = p_workspace_id and s.master_user_id = p_actor_user_id
      and s.setup_completed and p.status = 'active'
  ) then raise exception 'Only the active workspace master may transfer this role'; end if;
  if not exists (select 1 from public.profiles p where p.id = p_target_user_id and p.status = 'active')
    or not exists (select 1 from public.channel_members m where m.workspace_id = p_workspace_id and m.user_id = p_target_user_id) then
    raise exception 'The new master must be an existing active user of this workspace';
  end if;
  if cardinality(v_channels) <> (select count(distinct x) from unnest(v_channels) x) then raise exception 'Duplicate channel IDs'; end if;
  if cardinality(v_channels) <> (
    select count(*) from public.channels c where c.workspace_id = p_workspace_id and c.status = 'active' and c.id = any(v_channels)
  ) then raise exception 'One or more channels are unavailable'; end if;

  update public.workspace_setup set master_user_id = p_target_user_id, updated_at = now() where workspace_id = p_workspace_id;
  insert into public.workspace_members(workspace_id, user_id, role)
  values (p_workspace_id, p_target_user_id, 'owner'::public.workspace_role)
  on conflict (workspace_id, user_id) do update set role = 'owner'::public.workspace_role;
  insert into public.workspace_members(workspace_id, user_id, role)
  values (p_workspace_id, p_actor_user_id, 'admin'::public.workspace_role)
  on conflict (workspace_id, user_id) do update set role = 'admin'::public.workspace_role;

  update public.channel_members m set status = 'suspended', updated_at = now()
  where m.workspace_id = p_workspace_id and m.user_id = p_actor_user_id and m.status <> 'suspended'
    and not (m.channel_id = any(v_channels));
  insert into public.channel_members(workspace_id, channel_id, user_id, role, status, invited_by, accepted_at, updated_at)
  select p_workspace_id, c.id, p_actor_user_id, 'channel_admin'::public.channel_member_role,
    'active'::public.channel_member_status, p_actor_user_id, now(), now()
  from public.channels c where c.workspace_id = p_workspace_id and c.status = 'active' and c.id = any(v_channels)
  on conflict (channel_id, user_id) do update set status = 'active', role = 'channel_admin'::public.channel_member_role,
    accepted_at = coalesce(public.channel_members.accepted_at, now()), updated_at = now();

  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result, context)
  values (p_workspace_id, p_actor_user_id, 'workspace.master_transferred', 'workspace', p_workspace_id::text, 'success',
    jsonb_build_object('new_master_user_id', p_target_user_id, 'former_master_channel_ids', to_jsonb(v_channels)));
end;
$$;

create or replace function public.remove_workspace_user(
  p_workspace_id uuid,
  p_actor_user_id uuid,
  p_target_user_id uuid
) returns void
language plpgsql security definer set search_path = '' as $$
declare v_email text;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if p_actor_user_id = p_target_user_id then raise exception 'Master cannot remove itself'; end if;
  if not exists (
    select 1 from public.workspace_setup s join public.profiles p on p.id = s.master_user_id
    where s.workspace_id = p_workspace_id and s.master_user_id = p_actor_user_id
      and s.setup_completed and p.status = 'active'
  ) then raise exception 'Only the active workspace master may remove users'; end if;
  if not exists (select 1 from public.channel_members m where m.workspace_id = p_workspace_id and m.user_id = p_target_user_id)
    then raise exception 'Workspace user not found'; end if;
  select p.email into v_email from public.profiles p where p.id = p_target_user_id;
  update public.channel_members set status = 'suspended', updated_at = now()
    where workspace_id = p_workspace_id and user_id = p_target_user_id and status <> 'suspended';
  if v_email is not null then
    update public.user_invitations set status = 'revoked', updated_at = now()
      where workspace_id = p_workspace_id and email = lower(v_email) and status = 'pending';
  end if;
  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result, context)
  values (p_workspace_id, p_actor_user_id, 'member.removed_from_workspace', 'profile', p_target_user_id::text, 'success', '{}'::jsonb);
end;
$$;

create or replace function public.revoke_workspace_invitation(
  p_workspace_id uuid,
  p_actor_user_id uuid,
  p_invitation_id uuid
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if not exists (
    select 1 from public.workspace_setup s join public.profiles p on p.id = s.master_user_id
    where s.workspace_id = p_workspace_id and s.master_user_id = p_actor_user_id
      and s.setup_completed and p.status = 'active'
  ) then raise exception 'Only the active workspace master may revoke invitations'; end if;
  update public.user_invitations set status = 'revoked', updated_at = now()
  where id = p_invitation_id and workspace_id = p_workspace_id and status = 'pending';
  if not found then raise exception 'Pending invitation not found'; end if;
  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result, context)
  values (p_workspace_id, p_actor_user_id, 'invitation.revoked', 'invitation', p_invitation_id::text, 'success', '{}'::jsonb);
end;
$$;

revoke all on function public.update_workspace_user_channels(uuid, uuid, uuid, uuid[]) from public, anon, authenticated;
revoke all on function public.transfer_workspace_master(uuid, uuid, uuid, uuid[]) from public, anon, authenticated;
revoke all on function public.remove_workspace_user(uuid, uuid, uuid) from public, anon, authenticated;
revoke all on function public.revoke_workspace_invitation(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.update_workspace_user_channels(uuid, uuid, uuid, uuid[]) to service_role;
grant execute on function public.transfer_workspace_master(uuid, uuid, uuid, uuid[]) to service_role;
grant execute on function public.remove_workspace_user(uuid, uuid, uuid) to service_role;
grant execute on function public.revoke_workspace_invitation(uuid, uuid, uuid) to service_role;

-- The users screen looks up just the profile fields it displays and channel
-- membership status. Do not broaden the service role's profile read access.
grant select (workspace_id, user_id, channel_id, status, role) on public.channel_members to service_role;
grant select (id, full_name, email, status) on public.profiles to service_role;
