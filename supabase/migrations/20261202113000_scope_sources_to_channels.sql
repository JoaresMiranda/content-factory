-- Duplicate shared logical sources per channel before enforcing channel-scoped
-- relationships. Unreferenced sources stay unassigned (channel_id NULL) so no
-- content is discarded or attributed to an arbitrary channel.

alter table public.sources add column channel_id uuid;
alter table public.topic_sources add column channel_id uuid;
alter table public.source_categories add column channel_id uuid;
alter table public.sources drop constraint sources_workspace_id_url_key;

create temporary table source_channel_map on commit drop as
with source_scopes as (
  select ts.source_id, t.channel_id
  from public.topic_sources ts join public.topics t
    on t.id = ts.topic_id and t.workspace_id = ts.workspace_id
  union
  select sc.source_id, c.channel_id
  from public.source_categories sc join public.categories c
    on c.id = sc.category_id and c.workspace_id = sc.workspace_id
), numbered as (
  select s.id as old_source_id, s.workspace_id, ss.channel_id,
    row_number() over (partition by s.id order by ss.channel_id) as ordinal,
    case when row_number() over (partition by s.id order by ss.channel_id) = 1 then s.id else gen_random_uuid() end as target_source_id
  from public.sources s join source_scopes ss on ss.source_id = s.id
)
select * from numbered;

insert into public.sources (id, workspace_id, channel_id, name, url, type, description, is_active, last_accessed_at, created_at, updated_at)
select m.target_source_id, s.workspace_id, m.channel_id, s.name, s.url, s.type, s.description, s.is_active,
  s.last_accessed_at, s.created_at, s.updated_at
from source_channel_map m join public.sources s on s.id = m.old_source_id
where m.ordinal > 1;

update public.sources s set channel_id = m.channel_id
from source_channel_map m where m.ordinal = 1 and s.id = m.old_source_id;

update public.topic_sources ts set channel_id = t.channel_id, source_id = m.target_source_id
from public.topics t, source_channel_map m
where t.id = ts.topic_id and t.workspace_id = ts.workspace_id
  and m.old_source_id = ts.source_id and m.channel_id = t.channel_id;

update public.source_categories sc set channel_id = c.channel_id, source_id = m.target_source_id
from public.categories c, source_channel_map m
where c.id = sc.category_id and c.workspace_id = sc.workspace_id
  and m.old_source_id = sc.source_id and m.channel_id = c.channel_id;

alter table public.source_categories drop constraint source_categories_pkey;
alter table public.source_categories drop constraint source_categories_source_id_workspace_id_fkey;
alter table public.source_categories drop constraint source_categories_category_id_workspace_id_fkey;
alter table public.topic_sources drop constraint topic_sources_pkey;
alter table public.topic_sources drop constraint topic_sources_topic_id_workspace_id_fkey;
alter table public.topic_sources drop constraint topic_sources_source_id_workspace_id_fkey;

alter table public.sources add constraint sources_id_channel_workspace_unique unique (id, channel_id, workspace_id);
alter table public.sources add constraint sources_channel_workspace_fk
  foreign key (channel_id, workspace_id) references public.channels(id, workspace_id) on delete cascade;
alter table public.topics add constraint topics_id_channel_workspace_unique unique (id, channel_id, workspace_id);

alter table public.source_categories alter column channel_id set not null;
alter table public.topic_sources alter column channel_id set not null;
alter table public.source_categories
  add constraint source_categories_pkey primary key (source_id, category_id),
  add constraint source_categories_source_channel_fk foreign key (source_id, channel_id, workspace_id)
    references public.sources(id, channel_id, workspace_id) on delete cascade,
  add constraint source_categories_category_channel_fk foreign key (category_id, channel_id, workspace_id)
    references public.categories(id, channel_id, workspace_id) on delete cascade;
alter table public.topic_sources
  add constraint topic_sources_pkey primary key (topic_id, source_id),
  add constraint topic_sources_topic_channel_fk foreign key (topic_id, channel_id, workspace_id)
    references public.topics(id, channel_id, workspace_id) on delete cascade,
  add constraint topic_sources_source_channel_fk foreign key (source_id, channel_id, workspace_id)
    references public.sources(id, channel_id, workspace_id) on delete cascade;

create unique index sources_channel_url_unique on public.sources(workspace_id, channel_id, url) where channel_id is not null;
create index sources_channel_active_idx on public.sources(channel_id, is_active) where channel_id is not null;
create index source_categories_channel_idx on public.source_categories(workspace_id, channel_id, category_id);
create index topic_sources_channel_idx on public.topic_sources(workspace_id, channel_id, topic_id);

