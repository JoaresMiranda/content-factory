-- Server-only Supabase clients need explicit SQL grants in addition to bypassing RLS.
-- Keep these grants limited to the bootstrap and invitation operations used by the web server.
grant select on public.workspace_setup to service_role;
grant select, insert, update on public.user_invitations to service_role;
grant select, insert on public.invitation_channels to service_role;
grant insert on public.audit_logs to service_role;
grant usage, select on sequence public.audit_logs_id_seq to service_role;
