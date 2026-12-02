-- Additive multi-channel foundation and channel lifecycle.
-- Existing workspaces/channels/content are retained. Unexpected RLS policies abort
-- the migration so an uninspected remote customization is never silently dropped.

create type public.channel_member_role as enum ('channel_admin', 'editor', 'viewer');
create type public.channel_member_status as enum ('invited', 'active', 'suspended');
create type public.invitation_status as enum ('pending', 'accepted', 'revoked', 'expired');

alter table public.profiles
  add column full_name text,
  add column email text,
  add column avatar_url text,
  add column status text not null default 'active' check (status in ('active', 'disabled')),
  add column updated_at timestamptz not null default now();

update public.profiles p
set full_name = coalesce(nullif(p.display_name, ''), nullif(u.raw_user_meta_data->>'full_name', ''), nullif(u.raw_user_meta_data->>'name', '')),
    email = lower(u.email),
    avatar_url = coalesce(u.raw_user_meta_data->>'avatar_url', u.raw_user_meta_data->>'picture')
from auth.users u where u.id = p.id;

create or replace function public.handle_auth_user_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name, full_name, email, avatar_url)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'full_name', ''), nullif(new.raw_user_meta_data->>'name', '')),
    coalesce(nullif(new.raw_user_meta_data->>'full_name', ''), nullif(new.raw_user_meta_data->>'name', '')),
    lower(new.email),
    coalesce(new.raw_user_meta_data->>'avatar_url', new.raw_user_meta_data->>'picture')
  )
  on conflict (id) do update set
    full_name = coalesce(excluded.full_name, public.profiles.full_name),
    display_name = coalesce(excluded.display_name, public.profiles.display_name),
    email = coalesce(excluded.email, public.profiles.email),
    avatar_url = coalesce(excluded.avatar_url, public.profiles.avatar_url),
    updated_at = now();
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert or update of email, raw_user_meta_data on auth.users
for each row execute function public.handle_auth_user_profile();

create table public.workspace_setup (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  setup_completed boolean not null default false,
  master_user_id uuid references public.profiles(id) on delete restrict,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, master_user_id),
  check ((setup_completed = false and master_user_id is null and completed_at is null)
      or (setup_completed = true and master_user_id is not null and completed_at is not null))
);

create or replace function public.complete_workspace_setup(p_workspace_id uuid, p_master_user_id uuid, p_expected_email text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_user auth.users%rowtype;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text, 0));
  select * into v_user from auth.users where id = p_master_user_id for update;
  if not found or v_user.email_confirmed_at is null or lower(v_user.email) <> lower(trim(p_expected_email))
    or not exists (select 1 from auth.identities i where i.user_id = p_master_user_id and i.provider = 'google') then
    raise exception 'The authenticated Google identity does not match the configured bootstrap email';
  end if;
  if not exists (select 1 from public.workspaces w where w.id = p_workspace_id) then raise exception 'Workspace not found'; end if;
  insert into public.workspace_setup(workspace_id) values (p_workspace_id) on conflict (workspace_id) do nothing;
  perform 1 from public.workspace_setup where workspace_id = p_workspace_id for update;
  if exists (select 1 from public.workspace_setup where workspace_id = p_workspace_id and setup_completed) then
    raise exception 'Initial setup is already complete';
  end if;
  update public.workspace_setup set setup_completed = true, master_user_id = p_master_user_id,
    completed_at = now(), updated_at = now() where workspace_id = p_workspace_id;
  insert into public.workspace_members(workspace_id, user_id, role)
    values (p_workspace_id, p_master_user_id, 'owner'::public.workspace_role)
    on conflict (workspace_id, user_id) do update set role = 'owner'::public.workspace_role;
  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result)
    values (p_workspace_id, p_master_user_id, 'workspace.bootstrap_completed', 'workspace', p_workspace_id::text, 'success');
end;
$$;
revoke all on function public.complete_workspace_setup(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.complete_workspace_setup(uuid, uuid, text) to service_role;

create or replace function public.accept_user_invitation(p_token_hash text, p_user_id uuid, p_email text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_invitation public.user_invitations%rowtype; v_user auth.users%rowtype; v_link record;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  select * into v_user from auth.users where id = p_user_id for update;
  if not found or v_user.email_confirmed_at is null or lower(v_user.email) <> lower(trim(p_email))
    or not exists (select 1 from auth.identities i where i.user_id = p_user_id and i.provider = 'google') then
    raise exception 'A verified Google identity is required';
  end if;
  select * into v_invitation from public.user_invitations where token_hash = p_token_hash for update;
  if not found then raise exception 'Invitation not found'; end if;
  if v_invitation.status <> 'pending' then raise exception 'Invitation is no longer pending'; end if;
  if v_invitation.expires_at <= now() then
    update public.user_invitations set status = 'expired', updated_at = now() where id = v_invitation.id;
    insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result, reason)
      values (v_invitation.workspace_id, p_user_id, 'invitation.accept_blocked', 'invitation', v_invitation.id::text, 'blocked', 'Invitation expired');
    return null;
  end if;
  if lower(v_invitation.email) <> lower(trim(p_email)) then raise exception 'Google account does not match the invitation'; end if;
  if not exists (select 1 from public.invitation_channels where invitation_id = v_invitation.id) then raise exception 'Invitation has no channel grants'; end if;
  for v_link in select channel_id, workspace_id, role from public.invitation_channels where invitation_id = v_invitation.id loop
    insert into public.channel_members(workspace_id, channel_id, user_id, role, status, invited_by, invited_at, accepted_at)
      values (v_link.workspace_id, v_link.channel_id, p_user_id, v_link.role, 'active', v_invitation.invited_by, v_invitation.created_at, now())
      on conflict (channel_id, user_id) do update set role = excluded.role, status = 'active', invited_by = excluded.invited_by,
        invited_at = excluded.invited_at, accepted_at = now(), updated_at = now();
  end loop;
  update public.user_invitations set status = 'accepted', accepted_by = p_user_id, accepted_at = now(), updated_at = now() where id = v_invitation.id;
  insert into public.audit_logs(workspace_id, actor_user_id, action, resource_type, resource_id, result)
    values (v_invitation.workspace_id, p_user_id, 'invitation.accepted', 'invitation', v_invitation.id::text, 'success');
  return v_invitation.workspace_id;
end;
$$;
revoke all on function public.accept_user_invitation(text, uuid, text) from public, anon, authenticated;
grant execute on function public.accept_user_invitation(text, uuid, text) to service_role;

create table public.user_invitations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  email text not null check (email = lower(trim(email))),
  invited_by uuid not null references public.profiles(id) on delete restrict,
  status public.invitation_status not null default 'pending',
  token_hash text not null unique,
  expires_at timestamptz not null,
  accepted_by uuid references public.profiles(id) on delete set null,
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, workspace_id),
  check ((status = 'accepted' and accepted_by is not null and accepted_at is not null)
      or status <> 'accepted')
);
create unique index user_invitations_one_pending_email_idx
  on public.user_invitations(workspace_id, email) where status = 'pending';

create table public.invitation_channels (
  invitation_id uuid not null,
  workspace_id uuid not null,
  channel_id uuid not null,
  role public.channel_member_role not null,
  created_at timestamptz not null default now(),
  primary key (invitation_id, channel_id),
  foreign key (invitation_id, workspace_id) references public.user_invitations(id, workspace_id) on delete cascade,
  foreign key (channel_id, workspace_id) references public.channels(id, workspace_id) on delete cascade
);

create table public.channel_members (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null,
  channel_id uuid not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role public.channel_member_role not null,
  status public.channel_member_status not null default 'active',
  invited_by uuid references public.profiles(id) on delete set null,
  invited_at timestamptz,
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (channel_id, user_id),
  unique (id, channel_id, workspace_id),
  foreign key (channel_id, workspace_id) references public.channels(id, workspace_id) on delete cascade,
  check ((status = 'active' and accepted_at is not null) or status <> 'active')
);
create index channel_members_user_channel_status_idx on public.channel_members(user_id, channel_id, status);
create index channel_members_workspace_idx on public.channel_members(workspace_id, user_id);

-- Carry forward effective access only to channels that existed at migration time.
-- Legacy owner/admin is channel-scoped channel_admin; it does not become master.
insert into public.channel_members (workspace_id, channel_id, user_id, role, status, accepted_at)
select c.workspace_id, c.id, wm.user_id,
       case when wm.role in ('owner', 'admin') then 'channel_admin'::public.channel_member_role
            when wm.role = 'editor' then 'editor'::public.channel_member_role
            else 'viewer'::public.channel_member_role end,
       'active'::public.channel_member_status, now()
from public.workspace_members wm
join public.channels c on c.workspace_id = wm.workspace_id
on conflict (channel_id, user_id) do nothing;

create table public.audit_logs (
  id bigint generated always as identity primary key,
  workspace_id uuid references public.workspaces(id) on delete set null,
  channel_id uuid,
  actor_user_id uuid references public.profiles(id) on delete set null,
  action text not null,
  resource_type text not null,
  resource_id text,
  result text not null check (result in ('success', 'blocked', 'failure')),
  reason text,
  context jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index audit_logs_workspace_created_idx on public.audit_logs(workspace_id, created_at desc);
create index audit_logs_channel_created_idx on public.audit_logs(channel_id, created_at desc);

alter table public.channels
  add column status text not null default 'active' check (status in ('active', 'archived')),
  add column archived_at timestamptz,
  add column archived_by uuid references public.profiles(id) on delete set null,
  add column archive_reason text;
-- Preserve disabled legacy channels as archived, without inventing an actor.
update public.channels set status = 'archived', archived_at = now(), archive_reason = 'Desativado antes da migração multi-channel'
  where not is_active;
alter table public.channels add constraint channels_archive_fields_check
  check ((status = 'active' and archived_at is null and archived_by is null and archive_reason is null)
      or (status = 'archived' and archived_at is not null));

-- Strengthen key relationships so rows cannot combine entities from different channels.
alter table public.media_assets add constraint media_assets_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.scripts add constraint scripts_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.scripts drop constraint scripts_topic_id_workspace_id_fkey;
alter table public.scripts add constraint scripts_topic_channel_fk foreign key (topic_id, channel_id, workspace_id)
  references public.topics(id, channel_id, workspace_id) on delete cascade;

alter table public.production_jobs add constraint production_jobs_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.production_jobs drop constraint production_jobs_script_id_workspace_id_fkey;
alter table public.production_jobs add constraint production_jobs_script_channel_fk foreign key (script_id, channel_id, workspace_id)
  references public.scripts(id, channel_id, workspace_id) on delete cascade;

alter table public.videos drop constraint videos_production_job_id_workspace_id_fkey;
alter table public.videos add constraint videos_job_channel_fk foreign key (production_job_id, channel_id, workspace_id)
  references public.production_jobs(id, channel_id, workspace_id) on delete cascade;
alter table public.videos add constraint videos_id_channel_workspace_unique unique (id, channel_id, workspace_id);

alter table public.publications add constraint publications_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.publications drop constraint publications_video_id_workspace_id_fkey;
alter table public.publications add constraint publications_video_channel_fk foreign key (video_id, channel_id, workspace_id)
  references public.videos(id, channel_id, workspace_id) on delete cascade;

alter table public.video_metrics drop constraint video_metrics_publication_id_workspace_id_fkey;
alter table public.video_metrics add constraint video_metrics_publication_channel_fk foreign key (publication_id, channel_id, workspace_id)
  references public.publications(id, channel_id, workspace_id) on delete cascade;

-- Scene/media links carry an explicit channel for RLS and composite integrity.
alter table public.script_scenes add column channel_id uuid;
update public.script_scenes sc set channel_id = s.channel_id from public.scripts s
  where s.id = sc.script_id and s.workspace_id = sc.workspace_id;
alter table public.script_scenes alter column channel_id set not null;
alter table public.script_scenes add constraint script_scenes_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.script_scenes add constraint script_scenes_script_channel_fk foreign key (script_id, channel_id, workspace_id)
  references public.scripts(id, channel_id, workspace_id) on delete cascade;
alter table public.scene_media_assets add column channel_id uuid;
update public.scene_media_assets sma set channel_id = sc.channel_id from public.script_scenes sc
  where sc.id = sma.script_scene_id and sc.workspace_id = sma.workspace_id;
alter table public.scene_media_assets alter column channel_id set not null;
alter table public.scene_media_assets drop constraint scene_media_assets_script_scene_id_workspace_id_fkey;
alter table public.scene_media_assets drop constraint scene_media_assets_media_asset_id_workspace_id_fkey;
alter table public.scene_media_assets add constraint scene_media_scene_channel_fk foreign key (script_scene_id, channel_id, workspace_id)
  references public.script_scenes(id, channel_id, workspace_id) on delete cascade;
alter table public.scene_media_assets add constraint scene_media_asset_channel_fk foreign key (media_asset_id, channel_id, workspace_id)
  references public.media_assets(id, channel_id, workspace_id) on delete cascade;

create or replace function private.is_workspace_master(target_workspace uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) is not null and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.status = 'active')
    and exists (select 1 from public.workspace_setup ws
      where ws.workspace_id = target_workspace and ws.setup_completed and ws.master_user_id = (select auth.uid()));
$$;

create or replace function private.can_access_channel(target_channel uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) is not null and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.status = 'active') and exists (
    select 1 from public.channels c
    where c.id = target_channel and (
      private.is_workspace_master(c.workspace_id)
      or exists (select 1 from public.channel_members cm where cm.channel_id = c.id
        and cm.user_id = (select auth.uid()) and cm.status = 'active')
    )
  );
$$;

create or replace function private.has_channel_role(target_channel uuid, allowed_roles public.channel_member_role[])
returns boolean language sql stable security definer set search_path = '' as $$
  select (select auth.uid()) is not null and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.status = 'active') and exists (
    select 1 from public.channels c
    where c.id = target_channel and (
      private.is_workspace_master(c.workspace_id)
      or exists (select 1 from public.channel_members cm where cm.channel_id = c.id
        and cm.user_id = (select auth.uid()) and cm.status = 'active' and cm.role = any(allowed_roles))
    )
  );
$$;

create or replace function private.can_write_channel(target_channel uuid, allowed_roles public.channel_member_role[])
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.channels c where c.id = target_channel and c.status = 'active'
    and private.has_channel_role(c.id, allowed_roles));
$$;

create or replace function private.is_workspace_member(target_workspace uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_workspace_master(target_workspace) or exists (
    select 1 from public.channel_members cm where cm.workspace_id = target_workspace
      and cm.user_id = (select auth.uid()) and cm.status = 'active');
$$;

-- Legacy RPCs accept only workspace_id. Fail closed for non-masters until each
-- RPC has a channel-aware implementation; this prevents workspace-role bypass.
create or replace function private.has_workspace_role(target_workspace uuid, allowed_roles public.workspace_role[])
returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_workspace_master(target_workspace);
$$;

revoke all on function private.is_workspace_master(uuid), private.can_access_channel(uuid),
  private.has_channel_role(uuid, public.channel_member_role[]), private.can_write_channel(uuid, public.channel_member_role[])
  from public, anon;
grant execute on function private.is_workspace_master(uuid), private.can_access_channel(uuid),
  private.has_channel_role(uuid, public.channel_member_role[]), private.can_write_channel(uuid, public.channel_member_role[])
  to authenticated, service_role;

-- Fail closed if the remote database contains RLS policies not represented by the
-- repository's known migration history. Inspect/reconcile those policies first.
do $$
declare p record;
begin
  for p in
    select schemaname, tablename, policyname from pg_policies
    where (schemaname = 'public' and tablename = any(array[
      'workspaces','profiles','workspace_members','channels','categories','sources','source_categories','topics','topic_sources',
      'research_runs','scripts','script_versions','script_generation_runs','script_scenes','media_assets','scene_media_assets',
      'production_jobs','videos','platform_accounts','publications','video_metrics'
    ])) or (schemaname = 'storage' and tablename = 'objects' and (
      policyname like 'Workspace%' or coalesce(qual, '') ilike '%content-factory-media%'
      or coalesce(with_check, '') ilike '%content-factory-media%'
    ))
  loop
    if p.policyname <> all(array[
      'Members can read their workspaces','Owners and admins can update workspaces','Users can read their own profile',
      'Users can update their own profile','Members can read workspace membership','Owners and admins manage workspace membership',
      'Owners manage workspace membership','Admins can add editors and viewers','Admins can update non-owner members',
      'Admins can remove non-owner members','Members can read channels','Editors and admins manage channels','Admins manage channels',
      'Workspace members read categories','Admins manage categories','Workspace members read sources','Editors manage sources',
      'Workspace members read source categories','Editors manage source categories','Workspace members read topics','Editors manage topics',
      'Workspace members read topic sources','Editors manage topic sources','Workspace members read research runs','Editors manage research runs',
      'Workspace members read scripts','Workspace members read script versions','Workspace members read script scenes',
      'Workspace members read script generation runs','Workspace members read media assets','Editors create media assets',
      'Editors update media assets','Editors delete media assets','Workspace members read scene media links',
      'Editors create scene media links','Editors update scene media links','Editors delete scene media links',
      'Workspace members read production jobs','Workspace members read videos','Workspace members read platform connections',
      'Workspace members read publications','Workspace members read video metrics','Workspace members read media objects',
      'Workspace editors upload media objects','Workspace editors update media objects','Workspace editors delete media objects'
    ]) then
      raise exception 'Unexpected RLS policy %.%: %. Reconcile against the remote schema before migration.', p.schemaname, p.tablename, p.policyname;
    end if;
    execute format('drop policy %I on %I.%I', p.policyname, p.schemaname, p.tablename);
  end loop;
end;
$$;

alter table public.workspace_setup enable row level security;
alter table public.user_invitations enable row level security;
alter table public.invitation_channels enable row level security;
alter table public.channel_members enable row level security;
alter table public.audit_logs enable row level security;

create policy workspaces_read_authorized on public.workspaces for select to authenticated using (
  private.is_workspace_master(id) or exists (select 1 from public.channel_members cm
    where cm.workspace_id = id and cm.user_id = (select auth.uid()) and cm.status = 'active')
);
create policy workspaces_update_master on public.workspaces for update to authenticated
  using (private.is_workspace_master(id)) with check (private.is_workspace_master(id));
create policy profiles_read_self_or_master on public.profiles for select to authenticated using (
  id = (select auth.uid()) or exists (select 1 from public.workspace_setup ws where ws.master_user_id = (select auth.uid()))
);
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy workspace_members_read_self_or_master on public.workspace_members for select to authenticated using (
  user_id = (select auth.uid()) or private.is_workspace_master(workspace_id)
);
create policy channels_read_members on public.channels for select to authenticated using (private.can_access_channel(id));
create policy channels_insert_master on public.channels for insert to authenticated with check (private.is_workspace_master(workspace_id));
create policy channels_update_admin on public.channels for update to authenticated
  using (private.can_write_channel(id, array['channel_admin']::public.channel_member_role[]))
  with check (private.can_write_channel(id, array['channel_admin']::public.channel_member_role[]));
create policy workspace_setup_read_master on public.workspace_setup for select to authenticated using (private.is_workspace_master(workspace_id));
create policy channel_members_read_self_or_admin on public.channel_members for select to authenticated using (
  user_id = (select auth.uid()) or private.has_channel_role(channel_id, array['channel_admin']::public.channel_member_role[])
);
create policy invitations_read_master on public.user_invitations for select to authenticated using (private.is_workspace_master(workspace_id));
create policy invitation_channels_read_master on public.invitation_channels for select to authenticated using (private.is_workspace_master(workspace_id));
create policy audit_logs_read_admin on public.audit_logs for select to authenticated using (
  (channel_id is not null and private.has_channel_role(channel_id, array['channel_admin']::public.channel_member_role[]))
  or (channel_id is null and workspace_id is not null and private.is_workspace_master(workspace_id))
);

create policy categories_read_channel on public.categories for select to authenticated using (private.can_access_channel(channel_id));
create policy categories_write_channel on public.categories for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin']::public.channel_member_role[]));
create policy sources_read_channel on public.sources for select to authenticated using (
  (channel_id is not null and private.can_access_channel(channel_id))
  or (channel_id is null and private.is_workspace_master(workspace_id))
);
create policy sources_write_channel on public.sources for all to authenticated using (
  (channel_id is not null and private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  or (channel_id is null and private.is_workspace_master(workspace_id))
) with check (
  (channel_id is not null and private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  or (channel_id is null and private.is_workspace_master(workspace_id))
);
create policy source_categories_read_channel on public.source_categories for select to authenticated using (private.can_access_channel(channel_id));
create policy source_categories_write_channel on public.source_categories for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy topics_read_channel on public.topics for select to authenticated using (private.can_access_channel(channel_id));
create policy topics_write_channel on public.topics for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy topic_sources_read_channel on public.topic_sources for select to authenticated using (private.can_access_channel(channel_id));
create policy topic_sources_write_channel on public.topic_sources for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy research_runs_read_channel on public.research_runs for select to authenticated using (private.can_access_channel(channel_id));
create policy research_runs_write_channel on public.research_runs for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy scripts_read_channel on public.scripts for select to authenticated using (private.can_access_channel(channel_id));
create policy script_versions_read_channel on public.script_versions for select to authenticated using (
  exists (select 1 from public.scripts s where s.id = script_id and s.workspace_id = workspace_id and private.can_access_channel(s.channel_id))
);
create policy script_generation_runs_read_channel on public.script_generation_runs for select to authenticated using (
  exists (select 1 from public.topics t where t.id = topic_id and t.workspace_id = workspace_id and private.can_access_channel(t.channel_id))
);
create policy script_scenes_read_channel on public.script_scenes for select to authenticated using (
  private.can_access_channel(channel_id)
);
create policy media_assets_read_channel on public.media_assets for select to authenticated using (private.can_access_channel(channel_id));
create policy media_assets_write_channel on public.media_assets for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy scene_media_links_read_channel on public.scene_media_assets for select to authenticated using (private.can_access_channel(channel_id));
create policy scene_media_links_write_channel on public.scene_media_assets for all to authenticated
  using (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]))
  with check (private.can_write_channel(channel_id, array['channel_admin','editor']::public.channel_member_role[]));
create policy production_jobs_read_channel on public.production_jobs for select to authenticated using (private.can_access_channel(channel_id));
create policy videos_read_channel on public.videos for select to authenticated using (private.can_access_channel(channel_id));
create policy platform_accounts_read_channel on public.platform_accounts for select to authenticated using (private.can_access_channel(channel_id));
create policy publications_read_channel on public.publications for select to authenticated using (private.can_access_channel(channel_id));
create policy video_metrics_read_channel on public.video_metrics for select to authenticated using (private.can_access_channel(channel_id));

-- Existing Storage paths remain readable only when they resolve to a channel row.
create policy media_objects_read_channel on storage.objects for select to authenticated using (
  bucket_id = 'content-factory-media' and (
    exists (select 1 from public.media_assets ma where ma.storage_path = name and private.can_access_channel(ma.channel_id))
    or exists (select 1 from public.videos v where (v.video_storage_path = name or v.thumbnail_storage_path = name) and private.can_access_channel(v.channel_id))
  )
);
create policy media_objects_insert_channel on storage.objects for insert to authenticated with check (
  bucket_id = 'content-factory-media'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and exists (select 1 from public.channels c where c.workspace_id::text = (storage.foldername(name))[1]
    and c.id::text = (storage.foldername(name))[2]
    and private.can_write_channel(c.id, array['channel_admin','editor']::public.channel_member_role[]))
);
create policy media_objects_update_channel on storage.objects for update to authenticated using (
  bucket_id = 'content-factory-media' and exists (select 1 from public.media_assets ma where ma.storage_path = name
    and private.can_write_channel(ma.channel_id, array['channel_admin','editor']::public.channel_member_role[]))
) with check (
  bucket_id = 'content-factory-media' and exists (select 1 from public.media_assets ma where ma.storage_path = name
    and private.can_write_channel(ma.channel_id, array['channel_admin','editor']::public.channel_member_role[]))
);
create policy media_objects_delete_channel on storage.objects for delete to authenticated using (
  bucket_id = 'content-factory-media' and exists (select 1 from public.media_assets ma where ma.storage_path = name
    and private.can_write_channel(ma.channel_id, array['channel_admin','editor']::public.channel_member_role[]))
);

-- Secrets and resumable upload sessions remain server-only.
revoke all on public.workspace_setup, public.user_invitations, public.invitation_channels, public.audit_logs from public, anon, authenticated;
grant select on public.workspace_setup, public.user_invitations, public.invitation_channels, public.audit_logs to authenticated;
grant select on public.channel_members to authenticated;
revoke insert, update, delete on public.channels, public.channel_members, public.user_invitations,
  public.invitation_channels, public.audit_logs, public.workspace_members from authenticated;
grant select on public.channels to authenticated;
revoke update on public.profiles from authenticated;
grant update (display_name, full_name, avatar_url) on public.profiles to authenticated;
grant select on public.profiles, public.workspace_members to authenticated;
revoke all on public.platform_account_secrets, public.publication_upload_sessions from public, anon, authenticated;

-- Every row with a direct channel_id rejects new writes after archival, including
-- service-role/worker operations which bypass RLS.
create or replace function private.guard_active_channel_write()
returns trigger language plpgsql set search_path = '' as $$
declare v_status text;
begin
  if tg_table_name = 'sources' and new.channel_id is null then return new; end if;
  select c.status into v_status from public.channels c where c.id = new.channel_id for key share;
  if v_status is null then raise exception 'Channel not found'; end if;
  if v_status <> 'active' and current_setting('app.allow_archived_channel_write', true) is distinct from 'on' then
    raise exception 'Archived channels are read-only';
  end if;
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['categories','sources','source_categories','topics','topic_sources','research_runs','scripts','media_assets','production_jobs','videos','platform_accounts','publications','video_metrics'] loop
    execute format('create trigger guard_active_channel_write before insert or update on public.%I for each row execute function private.guard_active_channel_write()', t);
  end loop;
end;
$$;

create or replace function private.guard_related_active_channel_write()
returns trigger language plpgsql set search_path = '' as $$
declare v_channel_id uuid; v_status text; v_asset_channel uuid;
begin
  if tg_table_name = 'script_versions' then
    select channel_id into v_channel_id from public.scripts where id = new.script_id and workspace_id = new.workspace_id;
  elsif tg_table_name = 'script_generation_runs' then
    select channel_id into v_channel_id from public.topics where id = new.topic_id and workspace_id = new.workspace_id;
  elsif tg_table_name = 'script_scenes' then
    select channel_id into v_channel_id from public.scripts where id = new.script_id and workspace_id = new.workspace_id;
  elsif tg_table_name = 'scene_media_assets' then
    select s.channel_id into v_channel_id from public.script_scenes sc
      join public.scripts s on s.id = sc.script_id and s.workspace_id = sc.workspace_id
      where sc.id = new.script_scene_id and sc.workspace_id = new.workspace_id;
    select channel_id into v_asset_channel from public.media_assets where id = new.media_asset_id and workspace_id = new.workspace_id;
    if v_channel_id is distinct from v_asset_channel then raise exception 'Media and scene must belong to the same channel'; end if;
  elsif tg_table_name = 'platform_account_secrets' then
    select channel_id into v_channel_id from public.platform_accounts where id = new.platform_account_id and workspace_id = new.workspace_id;
  elsif tg_table_name = 'publication_upload_sessions' then
    select channel_id into v_channel_id from public.publications where id = new.publication_id and workspace_id = new.workspace_id;
  else
    raise exception 'Unsupported channel-bound table %', tg_table_name;
  end if;
  select status into v_status from public.channels where id = v_channel_id for key share;
  if v_status is null then raise exception 'Channel not found'; end if;
  if v_status <> 'active' and current_setting('app.allow_archived_channel_write', true) is distinct from 'on' then
    raise exception 'Archived channels are read-only';
  end if;
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['script_versions','script_generation_runs','script_scenes','scene_media_assets','platform_account_secrets','publication_upload_sessions'] loop
    execute format('create trigger guard_related_active_channel_write before insert or update on public.%I for each row execute function private.guard_related_active_channel_write()', t);
  end loop;
end;
$$;

create or replace function public.archive_channel(p_channel_id uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_channel public.channels%rowtype; v_job record;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_channel from public.channels where id = p_channel_id for update;
  if not found or not private.has_channel_role(v_channel.id, array['channel_admin']::public.channel_member_role[]) then
    raise exception 'Channel not found or insufficient permission';
  end if;
  if v_channel.status = 'archived' then return; end if;
  perform set_config('app.allow_archived_channel_write', 'on', true);
  update public.channels set status = 'archived', is_active = false, archived_at = now(), archived_by = auth.uid(), archive_reason = nullif(left(trim(coalesce(p_reason, '')), 500), '') where id = p_channel_id;
  for v_job in select id, queue_message_id from public.production_jobs where channel_id = p_channel_id and status in ('queued','rendering') for update loop
    update public.production_jobs set status = 'cancelled', completed_at = now(), last_error = 'Canal arquivado.' where id = v_job.id;
  end loop;
  update public.publications set status = 'cancelled', last_error = 'Canal arquivado.'
    where channel_id = p_channel_id and status in ('queued','uploading','scheduled');
  insert into public.audit_logs(workspace_id, channel_id, actor_user_id, action, resource_type, resource_id, result, reason)
    values (v_channel.workspace_id, p_channel_id, auth.uid(), 'channel.archived', 'channel', p_channel_id::text, 'success', nullif(left(trim(coalesce(p_reason, '')), 500), ''));
end;
$$;

create or replace function public.restore_channel(p_channel_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_channel public.channels%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_channel from public.channels where id = p_channel_id for update;
  if not found or not private.has_channel_role(v_channel.id, array['channel_admin']::public.channel_member_role[]) then
    raise exception 'Channel not found or insufficient permission';
  end if;
  if v_channel.status = 'active' then return; end if;
  update public.channels set status = 'active', is_active = true, archived_at = null, archived_by = null, archive_reason = null where id = p_channel_id;
  insert into public.audit_logs(workspace_id, channel_id, actor_user_id, action, resource_type, resource_id, result)
    values (v_channel.workspace_id, p_channel_id, auth.uid(), 'channel.restored', 'channel', p_channel_id::text, 'success');
end;
$$;

create or replace function public.delete_empty_channel(p_channel_id uuid, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_channel public.channels%rowtype; v_blocker text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_channel from public.channels where id = p_channel_id for update;
  if not found or not private.has_channel_role(v_channel.id, array['channel_admin']::public.channel_member_role[]) then
    raise exception 'Channel not found or insufficient permission';
  end if;
  if exists (select 1 from public.platform_accounts pa where pa.channel_id = p_channel_id) then
    v_blocker := 'O canal possui uma integração externa cadastrada. Arquive o canal para preservar as configurações e o histórico.';
  elsif exists (select 1 from public.topics where channel_id = p_channel_id)
     or exists (select 1 from public.research_runs where channel_id = p_channel_id)
     or exists (select 1 from public.categories where channel_id = p_channel_id)
     or exists (select 1 from public.sources where channel_id = p_channel_id)
     or exists (select 1 from public.source_categories where channel_id = p_channel_id)
     or exists (select 1 from public.topic_sources where channel_id = p_channel_id)
     or exists (select 1 from public.scripts where channel_id = p_channel_id)
     or exists (select 1 from public.media_assets where channel_id = p_channel_id)
     or exists (select 1 from public.production_jobs where channel_id = p_channel_id)
     or exists (select 1 from public.videos where channel_id = p_channel_id)
     or exists (select 1 from public.publications where channel_id = p_channel_id)
     or exists (select 1 from public.video_metrics where channel_id = p_channel_id) then
    v_blocker := 'O canal possui atividade ou histórico. Arquive o canal para preservar os dados.';
  end if;
  if v_blocker is not null then
    insert into public.audit_logs(workspace_id, channel_id, actor_user_id, action, resource_type, resource_id, result, reason)
      values (v_channel.workspace_id, p_channel_id, auth.uid(), 'channel.delete_blocked', 'channel', p_channel_id::text, 'blocked', v_blocker);
    return jsonb_build_object('deleted', false, 'reason', v_blocker);
  end if;
  insert into public.audit_logs(workspace_id, channel_id, actor_user_id, action, resource_type, resource_id, result, reason)
    values (v_channel.workspace_id, p_channel_id, auth.uid(), 'channel.deleted', 'channel', p_channel_id::text, 'success', nullif(left(trim(coalesce(p_reason, '')), 500), ''));
  delete from public.channels where id = p_channel_id;
  return jsonb_build_object('deleted', true);
end;
$$;

revoke all on function public.archive_channel(uuid, text), public.restore_channel(uuid), public.delete_empty_channel(uuid, text) from public, anon;
grant execute on function public.archive_channel(uuid, text), public.restore_channel(uuid), public.delete_empty_channel(uuid, text) to authenticated;

-- Render paths are now partitioned by workspace and channel. The active-state
-- check protects service-role completion calls as well as user-facing RLS.
create or replace function public.complete_render_job(p_message_id bigint, p_job_id uuid, p_workspace_id uuid,
  p_video_path text, p_thumbnail_path text, p_duration_seconds integer, p_file_size_bytes bigint)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_job public.production_jobs%rowtype; v_video_id uuid; v_prefix text;
begin
  select * into v_job from public.production_jobs where id = p_job_id and workspace_id = p_workspace_id for update;
  if not found or v_job.status <> 'rendering' then raise exception 'Active production job not found'; end if;
  perform 1 from public.channels where id = v_job.channel_id and status = 'active' for key share;
  if not found then raise exception 'Archived channels cannot complete renders'; end if;
  v_prefix := p_workspace_id::text || '/' || v_job.channel_id::text || '/renders/' || p_job_id::text || '/';
  if p_video_path <> (v_prefix || 'video.mp4') or p_thumbnail_path <> (v_prefix || 'thumbnail.jpg')
    or p_duration_seconds not between 1 and 180 or p_file_size_bytes not between 1 and 52428800 then
    raise exception 'Invalid render output';
  end if;
  select id into v_video_id from public.videos where production_job_id = p_job_id;
  if v_video_id is null then
    insert into public.videos (workspace_id, channel_id, production_job_id, script_version_id, video_storage_path, thumbnail_storage_path, duration_seconds, file_size_bytes)
      values (v_job.workspace_id, v_job.channel_id, v_job.id, v_job.script_version_id, p_video_path, p_thumbnail_path, p_duration_seconds, p_file_size_bytes)
      returning id into v_video_id;
  end if;
  update public.production_jobs set status = 'completed', completed_at = now(), last_error = null where id = p_job_id;
  perform pgmq.archive('render_jobs', p_message_id);
  return v_video_id;
end;
$$;
revoke all on function public.complete_render_job(bigint, uuid, uuid, text, text, integer, bigint) from public, anon, authenticated;
grant execute on function public.complete_render_job(bigint, uuid, uuid, text, text, integer, bigint) to service_role;

-- Replace legacy SECURITY DEFINER role checks with the channel owning each
-- addressed record. Existing business-state validation remains unchanged.
do $$
declare
  v_signature regprocedure;
  v_definition text;
  v_updated text;
  v_old text;
  v_new text;
begin
  for v_signature in select unnest(array[
    'public.begin_script_generation(uuid)'::regprocedure,
    'public.finish_script_generation(uuid,text)'::regprocedure,
    'public.create_script_version(uuid,uuid,uuid,jsonb)'::regprocedure,
    'public.decide_script_version(uuid,text,text)'::regprocedure,
    'public.begin_scene_voice_generation(uuid,text,numeric)'::regprocedure,
    'public.complete_scene_voice_generation(uuid,uuid)'::regprocedure,
    'public.cancel_scene_voice_generation(uuid)'::regprocedure,
    'public.start_video_production(uuid)'::regprocedure,
    'public.decide_video(uuid,text,text)'::regprocedure,
    'public.start_youtube_publication(uuid,text,text,text[],text,timestamptz)'::regprocedure,
    'public.disconnect_platform_account(uuid)'::regprocedure
  ]) loop
    v_definition := pg_get_functiondef(v_signature);
    v_updated := v_definition;
    if v_signature::text like 'begin_script_generation%' or v_signature::text like 'create_script_version%' then
      v_old := 'private.has_workspace_role(v_topic.workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'private.can_write_channel(v_topic.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[])';
      v_updated := replace(v_updated, v_old, v_new);
      if v_signature::text like 'create_script_version%' then
        v_updated := replace(v_updated, 'script_id, script_version_id, workspace_id, position, duration_seconds,', 'script_id, script_version_id, workspace_id, channel_id, position, duration_seconds,');
        v_updated := replace(v_updated, 'v_script_id, v_script_version_id, v_topic.workspace_id, v_position,', 'v_script_id, v_script_version_id, v_topic.workspace_id, v_topic.channel_id, v_position,');
      end if;
    elsif v_signature::text like 'finish_script_generation%' then
      v_old := 'private.has_workspace_role(v_run.workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'exists (select 1 from public.topics t where t.id = v_run.topic_id and t.workspace_id = v_run.workspace_id and private.can_write_channel(t.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[]))';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'decide_script_version%' then
      v_old := 'private.has_workspace_role(v_workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'exists (select 1 from public.script_versions sv join public.scripts s on s.id = sv.script_id and s.workspace_id = sv.workspace_id where sv.id = p_version_id and private.can_write_channel(s.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[]))';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'begin_scene_voice_generation%' then
      v_old := 'private.has_workspace_role(v_workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'exists (select 1 from public.script_scenes sc join public.scripts s on s.id = sc.script_id and s.workspace_id = sc.workspace_id where sc.id = p_scene_id and private.can_write_channel(s.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[]))';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'complete_scene_voice_generation%' then
      v_old := 'private.has_workspace_role(v_scene.workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'exists (select 1 from public.scripts s where s.id = v_scene.script_id and s.workspace_id = v_scene.workspace_id and private.can_write_channel(s.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[]))';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'cancel_scene_voice_generation%' then
      v_old := 'private.has_workspace_role(workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'exists (select 1 from public.script_scenes sc join public.scripts s on s.id = sc.script_id and s.workspace_id = sc.workspace_id where sc.id = p_scene_id and sc.workspace_id = workspace_id and private.can_write_channel(s.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[]))';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'start_video_production%' then
      v_old := 'private.has_workspace_role(v_version.workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'private.can_write_channel(v_script.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[])';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'decide_video%' or v_signature::text like 'start_youtube_publication%' then
      v_old := 'private.has_workspace_role(v_video.workspace_id, array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'private.can_write_channel(v_video.channel_id, array[''channel_admin'',''editor'']::public.channel_member_role[])';
      v_updated := replace(v_updated, v_old, v_new);
    elsif v_signature::text like 'disconnect_platform_account%' then
      v_old := 'private.has_workspace_role(v_account.workspace_id,array[''owner'',''admin'',''editor'']::public.workspace_role[])';
      v_new := 'private.can_write_channel(v_account.channel_id,array[''channel_admin'',''editor'']::public.channel_member_role[])';
      v_updated := replace(v_updated, v_old, v_new);
    end if;
    if v_updated = v_definition then raise exception 'Could not replace legacy authorization in %', v_signature; end if;
    execute v_updated;
  end loop;
end;
$$;

-- Do not allow clients to delete channels directly. Deletion is centralized above.
revoke insert, update, delete on public.channels from authenticated;
grant select on public.channels to authenticated;
grant insert (workspace_id, name, niche, language, slug, description, country_code, timezone, visual_identity)
  on public.channels to authenticated;
grant update (name, niche, language, slug, description, country_code, timezone, visual_identity)
  on public.channels to authenticated;

create or replace function private.sync_channel_active_flag()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status = 'archived' then new.is_active := false;
  elsif new.status = 'active' then new.is_active := true; end if;
  return new;
end;
$$;
create trigger channels_sync_active_flag before insert or update of status on public.channels
for each row execute function private.sync_channel_active_flag();

