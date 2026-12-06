# E-HAUL-SYSTEM

**Express Waste Solutions, Inc.** — *"WE TRANSPORT SOLUTIONS"*

Flutter app (web, desktop, mobile). Built so far: the public landing page and
the sign-in page (`/#/login`, or LOGIN / CLIENT PORTAL on the site). Opening
it, the landing truck and the "WE TRANSPORT / SOLUTIONS" headline glide into
the login page (shared `Hero`s: `truck3d/truck_hero.dart`,
`core/widgets/glide_text.dart`); going back reverses it. `FlightClip` keeps
them behind the sliding form panel.

## Run

```
flutter pub get
flutter run -d chrome      # or: -d windows / an Android or iOS device
```

## Structure

```
lib/
  main.dart                         App + theme + routes; starts AuthBootstrap
  core/config/app_config.dart       Supabase URL/key etc. from env.json
  core/
    theme/brand_colors.dart         Brand palette (lime, leaf, royal, electric, ink)
    theme/app_theme.dart            ThemeData, editorial text styles, breakpoints
    widgets/brand_logo.dart         LOGO SLOT — "e" emblem, no badge (assets/images/logo_emblem.png)
    widgets/pill_button.dart        Pill CTA buttons
    widgets/hover_builder.dart      Hover (mouse) / press (touch) state helper
    widgets/scroll_progress_builder.dart  Scroll-linked section progress
    widgets/interactive.dart        Reveal, tilt-on-hover, hover letters, cursor glow
    widgets/glide_text.dart         Headline that glides between pages
    widgets/flight_clip.dart        Keeps flying heroes behind a sliding panel
  features/landing/
    landing_page.dart               LandingShell (opening transition) + LandingPage
    data/landing_content.dart       All copy, modules, services, CTA actions
    painters/                       CustomPainters (light grid)
    truck3d/                        Scroll-driven 3D truck: camera, spring physics,
                                    scene painter, stage + hotspots
    sections/                       nav, hero, spotlight, operations
                                    track, modules carousel, services, footer
  features/auth/
    login_page.dart                 Sign-in page (brand panel + 3D truck | form)
    data/auth_models.dart           Session + subject attributes (ABAC), errors,
                                    field validation
    data/auth_repository.dart       AuthRepository interface + DemoAuthRepository
    data/supabase_auth_repository.dart  Supabase sign-in / reset / sign-out
    data/auth_bootstrap.dart        Chooses Supabase or demo at startup
    data/demo_accounts.dart         DEV-ONLY seed accounts for trying the flow
    widgets/                        form, fields, truck panel, reset dialog
  features/workspace/
    workspace_page.dart             Signed-in shell: sidebar / phone drawer, top bar
    workspace_policy.dart           Attributes → which workspace opens (UI only)
    data/workspace_models.dart      Trucks, drivers, trips, POs, LTR, invoices…
    data/workspace_store.dart       SAMPLE DATA + actions (swap for Supabase queries)
    widgets/ui.dart                 Cards, KPI tiles, tables, bar chart, stepper
    dashboards/                     super_admin (A1–A4), operations (B1–B6),
                                    finance (C1–C4), driver (D2–D5), client (E1–E4)
```

### Sign-in

One sign-in for everyone (email or Employee ID). Access control is
attribute-based (ABAC): each user's subject attributes (`user_type`,
`department`, `designation`, `organization`, `status`) live in their
Supabase `app_metadata`, and database Row Level Security policies decide what
they can see and do. The login page never asks for a role.

**Right now the app runs without a backend.** `AuthBootstrap.init()` (in
`main.dart`) always uses the local accounts in
`lib/features/auth/data/demo_accounts.dart`. The login page has a
**Quick access** row (Super Admin, Operations, Finance, Driver, Client) that
signs straight in to each dashboard, so no password is needed.

These local accounts are open to anyone who has the app. Don't put real
company data in it until a real backend is connected. The Supabase code
(`supabase_auth_repository.dart`, `supabase/`) is kept but not started.

### Dashboards

After sign-in, `WorkspacePolicy` reads the session's attributes and opens one
workspace:

| Attributes | Workspace |
| --- | --- |
| `user_type=staff`, `department=administration` | Super Admin — accounts, audit log, reports, and a preview of every other workspace |
| `user_type=staff`, `department=operations` or `fleet` | Operations — command center, Balasa dispatch, fleet & PMS, drivers, fuel audit |
| `user_type=staff`, `department=finance` | Finance — diesel PO desk, LTR liquidation, payroll, billing & aging |
| `user_type=driver` | Driver app — trip ticket stepper, odometer/fuel capture, expenses, rest status |
| `user_type=client` | Client portal — request a haul, tracking, manifest vault, company profile |
| anything else, or `status=deactivated` | "No workspace assigned yet" |

This only decides what the app *shows*. The database must enforce the same
rules with Row Level Security.

**The fleet, trip, finance and client records are sample data**
(`WorkspaceStore`, marked "SAMPLE DATA" in the top bar). Actions such as
dispatching or authorizing a PO work, but only for the current session.
They become real once the matching Supabase tables and RLS policies exist and
the store reads from them.

## Supabase setup

1. **Create a project** at https://supabase.com/dashboard.
2. **Run the database migration.** Dashboard → SQL Editor → paste and run
   `supabase/migrations/20261206000000_auth_abac.sql`.
   (Or with the Supabase CLI: `supabase link` then `supabase db push`.)
3. **Auth settings** (Dashboard → Authentication):
   - Sign In / Providers → Email: enabled. Turn **off** "Allow new users to
     sign up" — staff create accounts (spec A2).
   - URL Configuration → add your site URL (and `PASSWORD_RESET_REDIRECT`
     if you set one).
4. **Create users** in Authentication → Users → Add user (tick *Auto Confirm*):
   - email accounts: their real email;
   - Employee-ID accounts (drivers): `drv-0142@employees.e-haul.internal`
     (lower-case ID @ `EMPLOYEE_LOGIN_DOMAIN`). They sign in by typing
     `DRV-0142`.

   Then set each user's attributes + profile with
   `supabase/admin/create_accounts.sql` (edit the examples).
5. **Connect the app.** Copy `env.example.json` to `env.json` and fill in
   Project Settings → API → *Project URL* and *Publishable key*
   (`sb_publishable_…`, or the legacy `anon` key). `env.json` is git-ignored.
   **Never** put the `service_role` / secret key in the app.
6. **Run:**

   ```
   flutter run -d chrome --dart-define-from-file=env.json
   flutter build web --release --dart-define-from-file=env.json
   ```

Notes:

- Deactivating someone: set `status` to `deactivated` (see the SQL file)
  **and** ban the user in Authentication → Users so existing sessions end.
- Forgot password: email accounts get Supabase's reset email; Employee-ID
  accounts create a row in `password_reset_requests` for a dispatcher.
- "Keep me signed in" unticked → the session is dropped next time the app
  starts. Idle timeouts / session time-boxing are set in Authentication →
  Sessions (Supabase Pro).
- Lockout after repeated failures comes from Supabase Auth rate limits
  (Authentication → Rate Limits).
