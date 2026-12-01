# Recordly: UI Redesign Guide (2026-11-30)

Owner: Usama (Elguduwis). Repo: `iam4all26/recordly` (Flutter, Riverpod, Dio). Read this before touching any screen.
Follow the owner's Fast Delivery Guide: files first, short notes, never claim code was compiled or tested when it was not.

## 1. What this redesign is

A visual and navigation redesign of the existing Flutter app to match the owner's mockup ("Recordly Mobile App UI Concept v1.0"). It is layout only.
No API call, rule, validation, offline behaviour, permission or capability logic was changed anywhere.
Owner confirmed Redesign 1 built and installed on a phone ("it's indeed redesigned"). Redesigns 2 to 5 were not yet build-tested when this guide was written.

## 2. Progress

| Batch | ZIP | Files | Status |
|---|---|---|---|
| 1 | Recordly_UI_Redesign_1.zip | `lib/core/theme.dart`, `lib/main.dart`, `lib/screens/widgets.dart`, `school_code_screen.dart`, `login_screen.dart`, `home_screen.dart`, NEW `onboarding_screen.dart` | Built and installed by owner |
| 2 | Recordly_UI_Redesign_2.zip | `admin_overview_screen.dart`, `admin_leaves_screen.dart`, `admit_student_screen.dart`, `settings_screen.dart` | Delivered, awaiting build result |
| 3 | Recordly_UI_Redesign_3.zip | `attendance_screen.dart`, `scores_screen.dart`, `lessons_screen.dart` | Delivered, awaiting build result |
| 4 | Recordly_UI_Redesign_4.zip | `fees_screen.dart`, `receipt_screen.dart`, `fee_report_screen.dart`, `expenses_screen.dart` | Delivered, awaiting build result |
| 5 | Recordly_UI_Redesign_5.zip | `staff_attendance_screen.dart`, `payslips_screen.dart`, `leave_screen.dart`, `notifications_screen.dart`, `setup_screen.dart`, this guide | Delivered, awaiting build result |
| 6 | Recordly_UI_Redesign_6.zip | `theme.dart`, `widgets.dart` (adds `PickField`), 10 screens that had dropdowns, `admin_leaves_screen.dart` | Modern selection controls everywhere; delivered, awaiting build result |

Install order: extract 1, 2, 3, 4, 5 at the repository root, replacing files. Batches 2 to 5 need Batch 1 (they use the widget kit in `widgets.dart`).
No pubspec, API, workflow or asset change in any batch. No new packages.

All screens in the app now have the new look. Nothing is left from the original list.

## 3. Design system (do not drift from it)

Mockup look: deep Recordly blue, white rounded cards on a light grey page, bold headings, soft tinted icon tiles, rounded 14 px inputs and buttons, bottom navigation bar.

`lib/core/theme.dart`
- `kBrandBlue = 0xFF0B2A9E`: used as the theme seed only while no school is chosen. After a school is chosen the seed is the school's own colour (`parseHexColor(school.colorHex)`). This rule lives in `main.dart`.
- `buildTheme(seed, brightness)`: Material 3 from seed; page background `#F3F5FB` in light mode; cards white, radius 18, thin outline, no elevation; inputs radius 14 with primary focus border; buttons height 52 radius 14; `NavigationBarTheme` (height 68, primaryContainer indicator).
- Never hard-code the blue. Use `Theme.of(context).colorScheme` so school colours and dark mode keep working.

`lib/screens/widgets.dart` (the kit; reuse it, do not duplicate)
- `SchoolLogo`, `ErrorBox` (original).
- `brandGradient(cs)`: dark-to-bright gradient from `cs.primary`.
- `BrandMark(size)`: the app icon on a white rounded tile (uses `assets/icon/app_icon.png`).
- `CurvedHeader(child, padding, curve)`: gradient panel with curved bottom and light status-bar icons. Put `SafeArea(bottom: false)` inside it.
- `kAccents` / `accentAt(i)`: six accent colours (blue, green, orange, purple, teal, pink) for icon tiles.
- `AccentIcon(icon, color:, size:)`: tinted rounded icon tile.
- `StatTile(icon, label, value, color, onTap)`: dashboard number card.
- `SectionTitle(text)`: bold block heading.
- `PersonAvatar(photoUrl, name, radius)`: photo or initials.

Selection controls (Batch 6): NEVER use `DropdownButtonFormField`. Use `PickField<T>` from `widgets.dart` (same parameters: `value`, `decoration` with `labelText`, `items` as `DropdownMenuItem`s whose child is a `Text`, `onChanged`; `onChanged: null` disables it). It looks like an input field and opens a rounded bottom sheet with a tick on the current choice and a search box when there are more than 7 options. The theme also restyles bottom sheets (rounded top, drag handle), dialogs, date pickers, `SegmentedButton` (use `showSelectedIcon: false`), checkboxes and switches. Use `DialogThemeData` (Flutter 3.27 or newer).

Status badge pattern (used everywhere): `color.withValues(alpha: 0.14)` background, same-colour bold 12 px text, pill radius 20, NO border. Colours: green `#12A150`/`Colors.green.shade600` for done/paid/approved, orange for pending, red for rejected/unpaid.

Typography: headings `fontWeight: FontWeight.w800`, list titles `w600/w700`. Use `Theme.of(context).textTheme` styles with `copyWith`.

Rules from the owner (always): no emojis in UI text; English only; mobile first; keep existing behaviour; preserve structure and names.

## 4. App flow (Batch 1 decisions)

- `main.dart`: `Phase.loading` shows the gradient splash (`_Splash`). `Phase.needSchool` shows `OnboardingScreen` once, then `SchoolCodeScreen`. The "seen" flag is `SharedPreferences` key `onboarded_v1`. Users who already have a school never see the welcome pages.
- `school_code_screen.dart`: two steps inside one screen: find school, then "School found" card with Continue. `selectSchool` is only called on Continue.
- `login_screen.dart`: curved header with school logo and name; full-screen "Signing in..." overlay while `_busy`. "Forgot password?" only shows a snack bar (there is no reset endpoint).
- `home_screen.dart`: `NavigationBar` with Home, up to 3 role shortcuts, More.
  - Shortcuts are chosen by `_shortcutsFor` from features that already have a screen (`_screenFor` returns non-null). Admin: Fees, Reports, Attendance. Bursar: Fees, Reports, Expenses. Others: Attendance, Scores, Lessons.
  - IMPORTANT: a shortcut PUSHES the screen; it is not an embedded tab. `attendance_screen.dart` and `scores_screen.dart` call `Navigator.of(context).pop()` themselves (unsaved-changes `PopScope`). Embedding them in tabs would pop the whole home route. Do not change this without rewriting those two screens.
  - Home tab: header, welcome, `SyncBanner`, setup banner (staff), admin stats (`admin/summary` via `cachedGet`) or teacher stats (`staff/classes?feature=attendance`), quick actions (4), All features grid. Features without a screen are dimmed and show "X is coming soon".
  - More tab: profile card, Notifications (staff), Settings, full feature list.
  - To wire a new feature: add its capability and tile in `_tilesFor`, and its screen in `_screenFor`. Both the grid, quick actions, bottom bar and More list pick it up automatically.
- Offline banner (`main.dart` builder), sync banner and offline queue are unchanged.

## 5. How to continue (next work)

1. Owner sends build results for Batches 2 to 5. Fix any analyzer error with the smallest change and a small ZIP.
2. Check on a real phone: dark mode, small screens (360 px wide), long school names, status-bar icon colour on the blue headers, keyboard overlap on forms.
3. Parent and student dashboards from the mockup (Part 9 in the handover): there are no parent or student endpoints or screens yet. Build the API first (children list, results, fees, attendance, assignments, announcements), then screens using the same kit. Parent mockup: child selector dropdown, 2x2 action cards (Academic Report, Fees and Payments, Attendance, Assignments), recent activity. Student mockup: My Results, Assignments, Attendance, School Fees cards, announcements.
4. Not done on purpose: "Scan School QR Code" (needs a scanner package), location line under the school name (no data), announcements card (no endpoint), Students tab in the bottom bar (no student list screen).
5. Optional polish: replace the icon-only splash with an animated logo; add a custom launcher icon per the mockup in `assets/icon/app_icon.png`.

## 6. Method that worked (reuse it)

- Read only the screens being changed. Keep all state, controllers, API calls and dialogs byte-for-byte.
- Edit with scripted, whitespace-tolerant replacements that assert exactly one match and fail loudly. Rewrite only the `build` tail when the screen is simple.
- Check after each batch: bracket balance, that every import path exists, and that names used (`naira`, `PersonAvatar`, `accentAt`, providers) exist. Be honest that nothing was compiled: there is no Flutter toolchain in the assistant's environment. The owner builds on GitHub Actions (`kgit_build.yml`).
- Package changed files only, with their repo paths at the ZIP root, plus a short `PART_UI*_MANIFEST.txt`. No extra folders.
- Delivery note format: What changed / What to check / Files included / Verification.

## 7. Known risks to watch in build logs

- `withValues(alpha:)`, `CardThemeData`, `PopScope.onPopInvokedWithResult` need a recent Flutter (the app already used them before the redesign).
- `NavigationBarThemeData` and `WidgetState` need Flutter 3.22 or newer.
- If `AnnotatedRegion` or `SystemUiOverlayStyle` is reported missing, `widgets.dart` needs `import 'package:flutter/services.dart';` (it is already there).
- The ZIPs contain `lib/...` paths only. If a file lands in the wrong folder the build will report a missing import.
