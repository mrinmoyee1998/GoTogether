-- Removes the demo login, the sample host accounts and everything they created
-- (activities, join requests and reports cascade via foreign keys), plus the
-- nightly refresh job and function.
do $$
begin
  perform cron.unschedule(jobid) from cron.job where jobname = 'refresh-demo-data';
exception when others then null;
end $$;

drop function if exists public.refresh_demo_data();

delete from auth.users where id in (
  'd0000000-0000-4000-8000-00000000de30',
  'a1111111-1111-4111-8111-111111111111',
  'a2222222-2222-4222-8222-222222222222',
  'a3333333-3333-4333-8333-333333333333',
  'a4444444-4444-4444-8444-444444444444'
);
