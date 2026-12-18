-- =====================================================================
-- GoTogether demo data (Mumbai): launch focus = badminton in Bandra & Khar
--
-- What this creates:
--   * A DEMO LOGIN reviewers can use straight away:
--       email     demo@gotogether.test
--       password  TryGoTogether26
--     The demo user organises one plan that already has 2 join requests
--     waiting for approval, has 1 pending request and 1 accepted plan, so
--     every Dashboard tab has something in it.
--   * 4 clearly labelled SAMPLE host accounts (they cannot log in).
--   * 8 upcoming badminton plans in Bandra, Khar and Santacruz across this
--     weekend and next, dated relative to today in IST.
--
-- Everything lives in public.refresh_demo_data(). Running it again moves the
-- dates forward and resets the demo user (password, profile, plans,
-- requests). It does NOT touch real users or their requests.
-- The script also schedules the function nightly (02:00 IST) with pg_cron
-- when available, so the demo never goes stale or stays broken.
--
-- Hosted: Supabase Dashboard → SQL Editor → paste this whole file → Run
-- Local:  supabase db reset   (runs automatically)
-- Remove before a real launch: supabase/remove_demo_data.sql
-- =====================================================================

create or replace function public.refresh_demo_data()
returns void
language plpgsql
security definer
set search_path = public, extensions, auth
as $fn$
declare
  demo_id    constant uuid := 'd0000000-0000-4000-8000-00000000de30';
  demo_email constant text := 'demo@gotogether.test';
  demo_pass  constant text := 'TryGoTogether26';
  host_ids   constant uuid[] := array[
    'a1111111-1111-4111-8111-111111111111',
    'a2222222-2222-4222-8222-222222222222',
    'a3333333-3333-4333-8333-333333333333',
    'a4444444-4444-4444-8444-444444444444']::uuid[];
  plan_ids   uuid[];
  today date := (now() at time zone 'Asia/Kolkata')::date;
  sat   date;
begin
  -- Upcoming Saturday, at least 1 day ahead (so "this weekend" always has plans).
  sat := today + (case when 6 - extract(dow from today)::int <= 0
                       then 7 + (6 - extract(dow from today)::int)
                       else 6 - extract(dow from today)::int end);

  -- ---------- Accounts ----------
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token
  )
  select
    '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
    crypt(u.pass, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', u.full_name), now(), now(),
    '', '', '', '', '', '', '', ''
  from (values
    (host_ids[1], 'sample.host.ananya@example.com', 'Ananya Rao',   gen_random_uuid()::text),
    (host_ids[2], 'sample.host.kabir@example.com',  'Kabir Mehta',  gen_random_uuid()::text),
    (host_ids[3], 'sample.host.zara@example.com',   'Zara Shaikh',  gen_random_uuid()::text),
    (host_ids[4], 'sample.host.rohan@example.com',  'Rohan Iyer',   gen_random_uuid()::text),
    (demo_id,     demo_email,                       'Demo Reviewer', demo_pass)
  ) as u(id, email, full_name, pass)
  on conflict (id) do nothing;

  -- Always restore the demo login, even if someone changed the password or email.
  update auth.users set
    email = demo_email,
    encrypted_password = crypt(demo_pass, gen_salt('bf')),
    email_confirmed_at = coalesce(email_confirmed_at, now()),
    banned_until = null,
    updated_at = now()
  where id = demo_id;

  -- Email/password sign-in needs an identity row.
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), demo_id::text, demo_id,
          jsonb_build_object('sub', demo_id::text, 'email', demo_email, 'email_verified', true),
          'email', now(), now(), now())
  on conflict (provider_id, provider) do nothing;

  -- Profiles are auto-created by the signup trigger; fill them in.
  update public.profiles p set
    full_name = s.full_name,
    avatar_url = null,
    age_confirmed = true,
    city = 'Mumbai',
    neighbourhood = s.neighbourhood,
    bio = s.bio,
    interests = s.interests,
    onboarding_completed = true
  from (values
    (host_ids[1], 'Ananya Rao', 'Bandra',
     'Sample host account for the GoTogether demo. Plays doubles most Sunday mornings.',
     array['sports','food','social']),
    (host_ids[2], 'Kabir Mehta', 'Khar',
     'Sample host account for the GoTogether demo. Intermediate player, happy to rally with beginners.',
     array['sports','fitness']),
    (host_ids[3], 'Zara Shaikh', 'Santacruz',
     'Sample host account for the GoTogether demo. Picked up badminton again after moving to Mumbai.',
     array['sports','social']),
    (host_ids[4], 'Rohan Iyer', 'Bandra',
     'Sample host account for the GoTogether demo. Books courts early so nobody has to.',
     array['sports','fitness','social']),
    (demo_id, 'Demo Reviewer', 'Khar',
     'Shared demo account for reviewers. Data resets every night.',
     array['sports','social'])
  ) as s(id, full_name, neighbourhood, bio, interests)
  where p.id = s.id;

  -- ---------- Reset demo state ----------
  -- Remove anything the demo user created and any requests the demo and sample
  -- accounts made. Requests from real users are left alone.
  delete from public.activities where organiser_id = demo_id;
  delete from public.join_requests where user_id = demo_id or user_id = any(host_ids);

  -- ---------- Plans ----------
  -- day: SAT/SUN = coming weekend, SAT2/SUN2 = the weekend after.
  with src(id, organiser_id, title, description, day, start_time, venue_name, neighbourhood, maps_url, cost, max_p) as (
    values
    ('c0000001-0000-4000-8000-000000000001'::uuid, host_ids[1],
     'Sunday Morning Doubles — Bandra',
     'Casual doubles for all levels. If you can hold a racquet, you are welcome. Two courts booked for 2 hours and we rotate partners so everyone plays. Shuttles covered; court cost split equally.',
     'SUN', '07:00', 'Bandra Gymkhana Courts', 'Bandra', 'https://maps.google.com/?q=Bandra+Gymkhana+Mumbai', 250, 6),
    ('c0000001-0000-4000-8000-000000000002'::uuid, host_ids[2],
     'Saturday Morning Rally — Khar',
     'Intermediate-friendly singles and doubles. We warm up together, then play short games so nobody sits out long. Bring your own racquet; spare racquets available if you ask in your note.',
     'SAT', '07:30', 'Khar Gymkhana Badminton Hall', 'Khar', 'https://maps.google.com/?q=Khar+Gymkhana+Mumbai', 300, 4),
    ('c0000001-0000-4000-8000-000000000003'::uuid, host_ids[3],
     'Beginners'' Badminton — Santacruz',
     'Never played, or last played in school? This one is for you. Slow pace, basic grips and serves in the first 30 minutes, then easy doubles. Shoes with non-marking soles please.',
     'SAT', '17:00', 'Santacruz Sports Club', 'Santacruz', 'https://maps.google.com/?q=Santacruz+West+Mumbai', 200, 6),
    ('c0000001-0000-4000-8000-000000000004'::uuid, host_ids[4],
     'Sunday Evening Doubles — Bandra West',
     'Relaxed doubles after the weekend rush. Mixed levels, friendly games, chai at the stall outside afterwards for anyone who wants to stay.',
     'SUN', '18:00', 'St. Andrew''s Courts, Bandra West', 'Bandra', 'https://maps.google.com/?q=Bandra+West+Mumbai', 250, 4),
    ('c0000001-0000-4000-8000-000000000005'::uuid, host_ids[2],
     'Early Bird Singles — Khar',
     'Fast-paced singles for people who already play regularly. One court, 90 minutes, winner stays on. Court cost split equally.',
     'SUN', '06:30', 'Khar Gymkhana Badminton Hall', 'Khar', 'https://maps.google.com/?q=Khar+Gymkhana+Mumbai', 300, 3),
    ('c0000001-0000-4000-8000-000000000006'::uuid, host_ids[1],
     'Saturday Doubles + Breakfast — Bandra',
     'Two hours of doubles, then breakfast at a cafe on Hill Road for anyone who wants to stay. Everyone pays for their own order.',
     'SAT2', '07:00', 'Bandra Gymkhana Courts', 'Bandra', 'https://maps.google.com/?q=Bandra+Gymkhana+Mumbai', 250, 6),
    ('c0000001-0000-4000-8000-000000000007'::uuid, host_ids[3],
     'Beginners'' Badminton — Week 2',
     'The follow-up to last weekend''s beginners'' session. New people still welcome; we start with a short recap of grips and serves.',
     'SAT2', '17:00', 'Santacruz Sports Club', 'Santacruz', 'https://maps.google.com/?q=Santacruz+West+Mumbai', 200, 6),
    ('c0000001-0000-4000-8000-000000000008'::uuid, host_ids[4],
     'Sunday Mixed Doubles — Khar',
     'Mixed doubles, all levels. We pair people up on the spot so you do not need to bring a partner.',
     'SUN2', '08:00', 'Khar Gymkhana Badminton Hall', 'Khar', 'https://maps.google.com/?q=Khar+Gymkhana+Mumbai', 300, 6),
    -- The demo user's own plan, so reviewers can approve requests.
    ('c0000001-0000-4000-8000-0000000000d1'::uuid, demo_id,
     'Saturday Evening Doubles — Khar',
     'Friendly doubles after work-week fatigue. All levels, we rotate partners. Court cost split equally. (Demo plan: try accepting or declining the requests.)',
     'SAT', '19:00', 'Khar Gymkhana Badminton Hall', 'Khar', 'https://maps.google.com/?q=Khar+Gymkhana+Mumbai', 300, 4)
  ), ins as (
    insert into public.activities (
      id, organiser_id, title, description, category, activity_date, start_time,
      venue_name, neighbourhood, maps_url, estimated_cost, max_participants
    )
    select s.id, s.organiser_id, s.title, s.description, 'sports',
           case s.day when 'SAT' then sat when 'SUN' then sat + 1
                      when 'SAT2' then sat + 7 else sat + 8 end,
           s.start_time::time, s.venue_name, s.neighbourhood, s.maps_url, s.cost, s.max_p
    from src s
    on conflict (id) do update set
      title = excluded.title, description = excluded.description, category = excluded.category,
      activity_date = excluded.activity_date, start_time = excluded.start_time,
      venue_name = excluded.venue_name, neighbourhood = excluded.neighbourhood,
      maps_url = excluded.maps_url, estimated_cost = excluded.estimated_cost,
      max_participants = greatest(excluded.max_participants, public.activities.confirmed_count),
      cover_image_url = null, status = 'active'
    returning id
  )
  select array_agg(id) into plan_ids from ins;

  -- Older sample plans (from earlier versions of this seed) are retired.
  delete from public.activities
   where organiser_id = any(host_ids) and not (id = any(plan_ids));

  -- ---------- Requests ----------
  insert into public.join_requests (activity_id, user_id, status, message) values
    -- Sample hosts joining each other's plans (so "Who's going" is not empty)
    ('c0000001-0000-4000-8000-000000000001', host_ids[4], 'accepted', null),
    ('c0000001-0000-4000-8000-000000000001', host_ids[3], 'accepted', null),
    ('c0000001-0000-4000-8000-000000000002', host_ids[1], 'accepted', null),
    ('c0000001-0000-4000-8000-000000000003', host_ids[2], 'accepted', null),
    ('c0000001-0000-4000-8000-000000000006', host_ids[3], 'accepted', null),
    -- Demo user's plan: one confirmed, two waiting for the reviewer to decide
    ('c0000001-0000-4000-8000-0000000000d1', host_ids[4], 'accepted', 'In! I can bring spare shuttles.'),
    ('c0000001-0000-4000-8000-0000000000d1', host_ids[2], 'pending',  'Hi! I play most weekends, intermediate level. Would love to join.'),
    ('c0000001-0000-4000-8000-0000000000d1', host_ids[3], 'pending',  'Beginner here, moved to Santacruz recently. Is that okay?'),
    -- Demo user as a participant
    ('c0000001-0000-4000-8000-000000000004', demo_id, 'accepted', 'Free on Sunday evening, would love a game.'),
    ('c0000001-0000-4000-8000-000000000001', demo_id, 'pending',  'Hi Ananya! Casual player, happy to rotate partners.')
  on conflict (activity_id, user_id) do update set status = excluded.status, message = excluded.message;
end;
$fn$;

-- Only the database owner (SQL Editor / pg_cron) may run it.
revoke all on function public.refresh_demo_data() from public, anon, authenticated;

select public.refresh_demo_data();

-- Nightly refresh at 02:00 IST (20:30 UTC). Skipped quietly where pg_cron is unavailable.
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule(jobid) from cron.job where jobname = 'refresh-demo-data';
  perform cron.schedule('refresh-demo-data', '30 20 * * *', 'select public.refresh_demo_data()');
exception when others then
  raise notice 'pg_cron not available (%). Re-run this file to refresh demo dates.', sqlerrm;
end;
$cron$;
