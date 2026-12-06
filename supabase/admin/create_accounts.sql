-- ════════════════════════════════════════════════════════════════════════
--  Run in the Supabase SQL editor AFTER creating each user in
--  Dashboard → Authentication → Users → "Add user" (tick
--  "Auto Confirm User"). This sets their ABAC attributes and profile.
--
--  Email accounts (clients, office staff): use their real email.
--  Employee-ID accounts (drivers): create the user with the email
--    <employee-id in lowercase>@employees.e-haul.internal
--  e.g. DRV-0142 → drv-0142@employees.e-haul.internal
--  (must match EMPLOYEE_LOGIN_DOMAIN in env.json).
-- ════════════════════════════════════════════════════════════════════════

-- Example: a Super Admin who signs in by email.
update auth.users
set raw_app_meta_data = raw_app_meta_data || jsonb_build_object(
  'user_type',   'staff',
  'department',  'administration',
  'designation', 'Super Admin',
  'status',      'active'
)
where email = 'admin@your-company.com';

insert into public.profiles (id, employee_id, display_name, contact_email)
select id, 'EWS-0001', 'System Administrator', email
from auth.users where email = 'admin@your-company.com'
on conflict (id) do update
  set employee_id = excluded.employee_id,
      display_name = excluded.display_name;

-- Example: a driver who signs in with Employee ID DRV-0142.
update auth.users
set raw_app_meta_data = raw_app_meta_data || jsonb_build_object(
  'user_type',   'driver',
  'department',  'fleet',
  'designation', 'Field Driver',
  'status',      'active'
)
where email = 'drv-0142@employees.e-haul.internal';

insert into public.profiles (id, employee_id, display_name)
select id, 'DRV-0142', 'Juan Dela Cruz'
from auth.users where email = 'drv-0142@employees.e-haul.internal'
on conflict (id) do update
  set employee_id = excluded.employee_id,
      display_name = excluded.display_name;

-- Example: a client contact.
update auth.users
set raw_app_meta_data = raw_app_meta_data || jsonb_build_object(
  'user_type',    'client',
  'organization', 'Sample Plant Co.',
  'status',       'active'
)
where email = 'contact@sample-plant.com';

-- Deactivate someone (also ban them in Auth to end sessions immediately):
-- update auth.users
-- set raw_app_meta_data = raw_app_meta_data || '{"status":"deactivated"}'
-- where email = 'someone@your-company.com';
