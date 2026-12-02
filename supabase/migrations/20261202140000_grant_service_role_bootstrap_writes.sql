-- The initial setup server action creates the first workspace and synchronizes
-- the authenticated Google user's display name before completing the setup RPC.
-- Keep these server-only privileges narrow; RLS remains enabled for client roles.
grant select, insert on public.workspaces to service_role;
grant update (display_name, full_name) on public.profiles to service_role;
