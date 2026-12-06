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
  main.dart                         App + theme + routes (add module routes here)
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
    landing_page.dart               LandingShell (preloader → page) + LandingPage
    data/landing_content.dart       All copy, modules, services, CTA actions
    painters/                       CustomPainters (preloader ripple ring, light grid)
    truck3d/                        Scroll-driven 3D truck: camera, spring physics,
                                    scene painter, stage + telemetry overlay
    sections/                       preloader, nav, hero, spotlight, operations
                                    track, modules carousel, services, footer
  features/auth/
    login_page.dart                 Sign-in page (brand panel + 3D truck | form)
    data/auth_models.dart           Session + subject attributes (ABAC), errors,
                                    field validation
    data/auth_repository.dart       AuthRepository interface + DemoAuthRepository
    data/demo_accounts.dart         DEV-ONLY seed accounts for trying the flow
    widgets/                        form, fields, truck panel, reset dialog
```

### Sign-in

One sign-in for everyone (email or Employee ID). Access control is
attribute-based (ABAC): the session carries subject attributes (user type,
department, designation, organization, status) and the backend's policies
decide what each user can see and do — the login page never asks for a role.

Until the backend exists, `AuthRepository.instance` is a `DemoAuthRepository`
that accepts the seed accounts in `lib/features/auth/data/demo_accounts.dart`
(admin, operations, finance, driver, client, plus a deactivated one). It
behaves like the real service should: generic error messages, lockout after
5 failed attempts, 30-minute idle session (14 days with "keep me signed in").
Replace it with an API-backed implementation and delete the seed file before
release. After sign-in, `LoginPage` shows a snackbar; open the user's
workspace there once those modules exist.

All CTAs route through `LandingPage._handleAction(LandingAction)`. Swap the
snackbar there for real navigation as modules are built.
