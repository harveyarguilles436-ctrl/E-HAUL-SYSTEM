-- ════════════════════════════════════════════════════════════════════════
--  E-HAUL-SYSTEM · Auth + ABAC foundation (spec A1, A2, D1, E1)
--
--  Access is attribute-based. Each user's subject attributes live in
--  auth.users.raw_app_meta_data (→ JWT claim `app_metadata`), which only the
--  service role / dashboard can change:
--
--    user_type     staff | driver | client
--    department    administration | operations | finance | fleet | …
--    designation   free text job title, e.g. "Operations Admin"
--    organization  client company / plant (clients only)
--    status        active | deactivated
--
--  RLS policies call public.subject_attr('<key>') to evaluate them.
--  Attribute changes reach the JWT at the next token refresh (≤ 1 hour);
--  to cut someone off immediately, also ban the user in Auth.
-- ════════════════════════════════════════════════════════════════════════

-- ── ABAC helpers ─────────────────────────────────────────────────────────

-- A subject attribute of the caller, from the verified JWT ('' if absent).
create or replace function public.subject_attr(attr text)
returns text
language sql
stable
set search_path = ''
as $$
  select coalesce(auth.jwt() -> 'app_metadata' ->> attr, '')
$$;

-- True unless the caller's account is marked deactivated.
create or replace function public.subject_is_active()
returns boolean
language sql
stable
set search_path = ''
as $$
  select public.subject_attr('status') <> 'deactivated'
$$;

-- ── Profiles ─────────────────────────────────────────────────────────────

create table if not exists public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  employee_id   text unique
                check (employee_id ~ '^[A-Z]{2,4}-[0-9]{3,6}$'),
  display_name  text not null,
  contact_email text,
  phone         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

comment on table public.profiles is
  'Person details for each auth user. Access attributes live in app_metadata, not here.';

alter table public.profiles enable row level security;

create policy "profiles: read own"
  on public.profiles for select
  to authenticated
  using (id = (select auth.uid()) and (select public.subject_is_active()));

create policy "profiles: administration reads all"
  on public.profiles for select
  to authenticated
  using (
    (select public.subject_attr('user_type')) = 'staff'
    and (select public.subject_attr('department')) = 'administration'
    and (select public.subject_is_active())
  );

create policy "profiles: administration manages"
  on public.profiles for all
  to authenticated
  using (
    (select public.subject_attr('user_type')) = 'staff'
    and (select public.subject_attr('department')) = 'administration'
    and (select public.subject_is_active())
  )
  with check (
    (select public.subject_attr('user_type')) = 'staff'
    and (select public.subject_attr('department')) = 'administration'
    and (select public.subject_is_active())
  );

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ── Password reset requests for Employee-ID accounts (spec D1) ───────────
-- Drivers sign in with an Employee ID and have no inbox, so "forgot
-- password" queues a request that a dispatcher verifies in person.

create table if not exists public.password_reset_requests (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references auth.users (id) on delete cascade,
  requested_at timestamptz not null default now(),
  resolved_at  timestamptz,
  resolved_by  uuid references auth.users (id)
);

create index if not exists password_reset_requests_open_idx
  on public.password_reset_requests (user_id)
  where resolved_at is null;

alter table public.password_reset_requests enable row level security;

create policy "reset requests: dispatch & admin read"
  on public.password_reset_requests for select
  to authenticated
  using (
    (select public.subject_attr('user_type')) = 'staff'
    and (select public.subject_attr('department')) in
        ('operations', 'fleet', 'administration')
    and (select public.subject_is_active())
  );

create policy "reset requests: dispatch & admin resolve"
  on public.password_reset_requests for update
  to authenticated
  using (
    (select public.subject_attr('user_type')) = 'staff'
    and (select public.subject_attr('department')) in
        ('operations', 'fleet', 'administration')
    and (select public.subject_is_active())
  )
  with check (resolved_by = (select auth.uid()));

-- Callable without signing in. Always returns nothing, whether or not the ID
-- exists, so it can't be used to discover accounts. At most one open
-- request per account per hour.
create or replace function public.request_employee_password_reset(
  p_employee_id text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
begin
  select p.id into v_user
  from public.profiles p
  where p.employee_id = upper(trim(p_employee_id));

  if v_user is null then
    return;
  end if;

  if exists (
    select 1 from public.password_reset_requests r
    where r.user_id = v_user
      and r.resolved_at is null
      and r.requested_at > now() - interval '1 hour'
  ) then
    return;
  end if;

  insert into public.password_reset_requests (user_id) values (v_user);
end;
$$;

revoke all on function public.request_employee_password_reset(text) from public;
grant execute on function public.request_employee_password_reset(text)
  to anon, authenticated;

-- ── Data API grants ──────────────────────────────────────────────────────
-- The project doesn't auto-grant API access to new tables, so grant it
-- explicitly. RLS above still decides which rows each user can touch.

grant usage on schema public to anon, authenticated;

grant execute on function public.subject_attr(text) to anon, authenticated;
grant execute on function public.subject_is_active() to anon, authenticated;

grant select, insert, update, delete on public.profiles to authenticated;
grant select, update on public.password_reset_requests to authenticated;
