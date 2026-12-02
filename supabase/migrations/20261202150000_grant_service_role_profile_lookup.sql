-- PostgREST requires SELECT on filtered columns in UPDATE requests.
-- Expose only the profile identifier to the server-side service role.
grant select (id) on public.profiles to service_role;
