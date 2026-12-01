# Recordly: Handover Note (2026-11-30, updated after Part 8b)

Owner: Usama Musa Gudu (Elguduwis). Product: Recordly, a multi-tenant school management system.
Use this note to continue the work in another AI tool. Read sections 1 and 2 first.

NEW (2026-12-01): the UI redesign is finished (see `RECORDLY_UI_GUIDE.md`) and the admin plan is written. For admin work read section 8, then `docs/ADMIN_PLAN.md` and `docs/WEBSITE_ADMIN_MAP.md`.

## 0. Progress by part (read this first)

| Part | What | Status |
|---|---|---|
| 1 | Mobile API foundation (`api/v1`: health, lookup, branding, login, logout, me, setup-status, devices) | Delivered. Health and lookup confirmed live; login and the rest worked in later app testing |
| 2 | Flutter app shell (repo `iam4all26/recordly`): school code, branding, login, secure token, role-aware home, setup screen, settings | Built on GitHub Actions and tested by the owner |
| 3 | Staff attendance (take student attendance) and Enter scores | Built and tested by the owner |
| 4 | Lesson notes: browse by class, subject, term, week; read notes; approve or reject (admin, head teacher) | Delivered; used by the owner |
| 5a | Own payslips (`GET /payslips`), leave requests (`GET /leave`, `POST /leave/request`) | Delivered. No email or SMS to the admin for leave requests |
| 5b | Staff GPS sign in and sign out (geolocator). Stricter than the website: position required when a geofence is set, mock locations refused | Delivered |
| 6a | Bursar: collect fees by class, record payment, payment history, debtors (`/fees/*`) | Delivered; owner continued to 6b |
| 6b | Receipts (view, copy text), fee report, expenses (`/fees/receipt`, `/fees/report`, `/expenses*`) | Delivered |
| 7a | Admin overview cards and leave approvals (`admin_overview_screen.dart`, `admin_leaves_screen.dart`) | Built outside this chat; owner confirmed working |
| 7b | Admit student (`admit_student_screen.dart`; API files `admit.php`, `admit_options.php`, `admit_create.php`, `admit_fees.php`) | Owner confirmed working. Use `recordly_api_part7b__1_.zip` (the fixed one) |
| 8a | Offline cache and offline write queue (app only, no API change): see section 0c | Delivered 2026-11-30, NOT yet tested |
| 8b | Push notifications (Firebase Cloud Messaging, queue table, cron sender). See section 0d | Delivered 2026-11-30, NOT yet tested. Needs the one-time setup in `PUSH_SETUP.txt` |
| 9 | Parent and student features | Last, by the owner's decision |

PLAN CHANGE (owner, 2026-11-30): parents and students are the minority, so staff features (admin, bursar, teachers) come first. The old Parts 3 to 5 (parent, teacher, student) were replaced by the order above.

Delivered ZIPs for the mobile work (names are the file names the owner has):
- Part 2: `recordly_app_part2.zip` (repo root: pubspec.yaml, analysis_options.yaml, lib/main.dart, lib/core/*, lib/screens/*)
- Part 3: `recordly_api_part3.zip` (public_html) and `recordly_app_part3.zip` (repo root)
- Part 4: `recordly_api_part4.zip` (public_html) and `recordly_app_part4.zip` (repo root)
Install the API ZIP first, then build the app. Later ZIPs replace `api/v1/index.php` and `lib/screens/home_screen.dart`, so always keep the newest version of those two files.

### Part 2 (app) notes
- Stack actually used: flutter_riverpod, dio, flutter_secure_storage, shared_preferences, cached_network_image. go_router was NOT used; `lib/main.dart` switches screens by phase (loading, needSchool, needLogin, ready). English only. Not done: pinned home-screen shortcut, Hausa.
- School lookup calls `https://recordly.ng/api/v1/schools/lookup?code=`; then `GET {api_base}branding`. Token in secure storage; school and last profile cached in shared_preferences for instant start and offline fallback.
- `lib/core/state.dart` holds the controller. `authed(method, path, query, body)` adds the bearer token and sends the user to sign-in on a 401. All new screens call it.
- Home menu is built from capabilities in `lib/screens/home_screen.dart` (tile list). A tile opens a screen only if wired there; others show "coming soon". To add a feature: add the screen, then wire its capability in `_TileCard.onTap`.
- No emojis anywhere in UI text (owner's rule).

### Part 3 (API and app) notes
Routes: `GET /staff/classes?feature=attendance|scores`, `GET /attendance/class?class_id&date`, `POST /attendance/save`, `GET /scores/options?class_id`, `GET /scores/sheet?class_id&subject_id`, `POST /scores/save`. Shared rules in `api/v1/lib/staff.php`, copied from the website:
- Attendance: admin sees all classes; teacher sees classes where `classes.teacher_id` is them. Admin student list uses `student_session_history` for the current session; teacher list uses active students. Statuses present, absent, late; both morning and afternoon required in the app. Saving is refused for future dates, holidays (`holidays` table) and non-working days (`settings.working_days`).
- Scores: admin, super_admin, ict_officer, registrar see all classes; teacher sees own classes. Subjects must have a `teacher_assignments` row for the class, current session and term. Limits come from `settings` (assessment_type, max_ca1, max_ca2, max_exam; "Test + Exam" mode has no CA2).
- Capabilities changed in `lib/capabilities.php`: head_teacher no longer has `attendance.mark` or `scores.enter` (the website does not allow them); ict_officer gained `scores.enter`.
- Known difference from the website: the app saves a score of 0 as 0; the website turns 0 into blank.

### Part 4 (API and app) notes
Routes: `GET /lessons/classes`, `GET /lessons/subjects?class_id`, `GET /lessons/weeks?class_id&subject_id&term_id`, `GET /lessons/topics?week_id`, `POST /lessons/review {note_id, action: approve|reject, reason}`. Rules in `api/v1/lib/lessons.php`, copied from `lessons/lesson_notes.php`:
- Terms are fixed ids 1, 2, 3. Teachers always use `admin_settings.current_teacher_term_id`; admin and head teacher can pick a term.
- Classes: admin all; teacher from `teacher_assignments`; head teacher from `head_teacher_assignments` (sections).
- A note's text is returned (as plain text, HTML stripped) only to admin, head teacher, the author, or anyone once approved.
- Review: admin or head teacher only. Stricter than the website: a head teacher can only review notes of classes in their own sections. The app requires a reason on reject.
- Not in the app yet (still website only): writing and editing notes (rich HTML), media upload, AI lesson generator, PDF and bulk download.

## 0b. Things to confirm next session
- Part 4: build the app and test with a teacher (own pending note), an admin and a head teacher (approve and reject), then check the status on the website.
- Check `error_log` for lines starting `[API]` after any failure.


## 0c. Part 8a: offline cache and write queue (app only)
Files: `lib/core/offline.dart` (OfflineStore, SyncController, `staleProvider`), `lib/screens/sync_banner.dart`, `lib/main.dart` (offline banner, 45 second sync timer, sync on resume), `lib/core/state.dart` (`cachedGet`, `sendQueued`, cache cleared in `_clearSession`), home screen shows the banner.
- `cachedGet(path, query)` replaces `authed('GET', ...)` in attendance, scores, lessons, payslips, leave, fees (options, roster, audit, debtors) and receipt screens. A successful GET saves a copy in shared_preferences (max 60 entries, per school and user). With no connection (ApiException `isNetwork`) the saved copy is returned and a "No connection. Showing information saved on ..." bar appears. A screen never opened before shows an error.
- `sendQueued(path, body, label, dedupeKey)` is used for `attendance/save` and `scores/save` only. A network failure queues the change on the phone; a server rejection (closed day, invalid score) is shown at once and not queued. A newer change with the same dedupeKey replaces the older one. The queue is flushed in order; a rejected item goes to a "not accepted" list with Dismiss. These saves are upserts, so repeating one is harmless; last write wins if someone else saved in between.
- NOT queued on purpose: fee payments, expenses, admissions, leave review, lesson review (money and numbering need the server).
- Saved copies are erased on sign out or session end; the queue is kept (it is per user) so unsent work is not lost.
- Dismissed or failed items need to be entered again by the user. Not tested on a device.


## 0d. Part 8b: push notifications
The owner does not want the Play Store release in this plan (dropped; do not raise it). Hausa is also dropped (English only).
Design: the API only WRITES notices to a queue; a cPanel cron job sends them through FCM HTTP v1. No Composer.
- Server: `api/v1/lib/push.php` (table `api_push_queue`, created on first use per school database; `api_push_enqueue`, `api_push_enqueue_role`), `endpoints/push_audiences.php`, `push_send.php` (admin only: all staff or one role), `push_test.php` (anyone, to own phones), `devices_remove.php` (called on sign out), `cron/push_sender.php` (CLI only; loops active tenants, signs a JWT with the service account key using openssl, sends with curl, retries network errors up to 5 times, clears tokens FCM says are dead, expires old notices after 2 days).
- Events wired so far: a staff leave request notifies the admins (`leave_request.php`); approving or rejecting a lesson note notifies its author (`lessons_review.php`); admin "Send notification" screen; "Send a test to this phone". NOT wired: the admin leave decision (the 7a endpoint `admin_leave_review` was built outside this chat), fees, attendance, website-side events.
- App: `lib/core/push.dart` starts Firebase from `assets/firebase_config.json` (apiKey, appId, messagingSenderId, projectId copied from google-services.json; no google-services Gradle plugin and no change to the K-Git workflow), asks for notification permission, registers the token through `POST /devices` (also stored as `fcm_token_v1` so every re-login keeps it). `lib/screens/notifications_screen.dart` (tile "Notifications" for all staff). A notice that arrives while the app is open shows as a snack bar; in the background Android shows it from the notification payload.
- One-time setup is in `PUSH_SETUP.txt`: Firebase Android app with package `com.kainuwa.recordly`, the four values in `assets/firebase_config.json`, the service account JSON uploaded to `/home/ACCOUNT/fcm_service_account.json` (outside public_html), and a cron job every minute.
- Packages added: firebase_core ^4.15.1, firebase_messaging ^16.7.1 (not compiled by the assistant; if the build fails on Firebase, send the log).
- Not done: tapping a notice does not open a specific screen (it just opens the app); no custom notification icon or channel; parents and students are not sent anything.

## 1. Project and working rules

- Stack: pure PHP, MySQL/MariaDB with PDO, Tailwind, TCPDF, on cPanel shared hosting. Flutter built through GitHub Actions for mobile. The owner works from an Android phone.
- Multi-tenant: one codebase, one subdomain and one database per school, plus a global registry database (`kainuwaa_global`, table `tenants`). Constants/variables in site code: `$pdo` (school DB), `$global_pdo`, `SCHOOL_ID`, `IS_SCHOOL`, `SCHOOL_NAME`.
- Owner's protocol (KPDP), always follow:
  - Give COMPLETE, upload-ready files (no "edit this part", no placeholders), with correct relative paths, ZIPs that replace files on extraction, and a short manifest.
  - SQL only through phpMyAdmin. No terminal, SSH or Composer instructions.
  - Never claim code was tested or deployed unless it really was. Separate verified facts from assumptions.
  - Files first, short explanation after (the owner is on a limited free plan with waits of about 5 hours).
  - Communicate in English. No UI emojis. Mobile-first UI.
  - The owner does NOT want to run SQL alterations on existing school databases. Fixes go into the new-school schema instead.
- Never touch existing logic unless the task says so. New features are added beside the old code.

## 2. Install order for everything delivered so far

Extract each ZIP into the site root (`public_html`), replacing files:

1. `setup_guard.zip` (includes/auth.php, includes/prerequisites.php, includes/prerequisites_page.php)
2. `admin_hubs.zip` (admin/hub.php)
3. `admin_dashboard_checklist.zip` (admin/dashboard.php, with the setup checklist card and the "Where to?" button)
4. `logo_update.zip` (super_admin/schools.php, create_school.php, helpers: logo upload, welcome message, trial option). Make sure `super_admin/schools.php` is this latest version; an older copy on the server logged "headers already sent ... schools.php line 39".
5. `db_schema_fixed.zip` (includes/db_schema.sql: utf8mb4 everywhere, no AUTO_INCREMENT counters, 143 tables, payroll deduction columns included)
6. `recordly_api_part1.zip` (api/v1/..., the mobile API foundation)
7. Earlier ZIPs (already delivered and confirmed working): `recordly_trial_watermark.zip`, `recordly_errorlog_fixes.zip`, `schools_trial_option.zip`, `schools_ui_update.zip`, `create_school_update.zip`, `welcome_message_update.zip`.

Do NOT run `fix_existing_school_db.sql` unless the owner decides to.

## 3. What has been done

### 3.1 Earlier work (confirmed working by the owner)
- Recordly watermark on PDFs and receipts for free-trial schools only (`includes/trial_watermark.php`, inserted before `$pdf->Output(` in 21 PDF files).
- `is_trial` option in `super_admin/schools.php` and manual school creation (`create_school.php`), trial days, trial signup ledger type.
- UI refresh of both school pages: toasts, copy buttons, auto-scroll, mobile fixes, flat list.
- Error-log fixes (finance/review_applications, admin/manage_staff, teacher/dashboard, manage-students/view_scores, staff/attendance_records, includes/footer, super_admin/manage_menu, tcpdf, includes/config.php connection-busy retry).
- New-school schema cleanup: IDs start at 1, utf8mb4_unicode_ci everywhere.
- Saved WhatsApp welcome message with fallbacks and a trial variant (`super_admin/includes/welcome_message.php`).
- School logo upload (creation and manage schools), real school icons on the schools list (`super_admin/includes/school_logo.php`).

### 3.2 Setup guard (friendly "set this up first" screen)
- `includes/prerequisites.php`: `recordly_prereq_checks()` (key => label, hint, url, button, SQL count), `recordly_prereq_map()` ("folder/file.php" => keys), `recordly_prereq_missing($pdo,$keys)`, `recordly_prereq_guard()`.
- Behaviour: GET page loads only; AJAX/JSON skipped; a failing check counts as satisfied; "Open this page anyway" skip lasts 30 minutes; non-admins see "ask your school administrator".
- `includes/auth.php` calls the guard after access control and shows `includes/prerequisites_page.php` at global scope.
- Checks now: session, term, section, class, subject, teacher, assignment (any), assignment_now (current session and term), student, fee_structure, salary_level, salary, hostel_room, route, book, inv_category, inv_item, location, tt_config, frequency, hr_template.
- About 81 pages are mapped (finance, payroll, students, scores, timetable, exams, hostel, transport, library, inventory, HR, etc.). Setup pages themselves are deliberately NOT guarded. To extend: add a check and list its key for a page in the map; no change inside the page is needed.

### 3.3 Dashboard and navigation
- `admin/dashboard.php`: a "Finish setting up your school" checklist card (hidden when complete, "Hide for today") and a "Where to?" button linking to the hub.
- `admin/hub.php`: task hubs (Students, Fees & Money, Staff & Payroll, Classes & Timetable, Exams & Results, Messages & SMS, Hostel/Transport/Library/Store) with cards, search box, and "Setup needed" badges. Admin only.
- Sidebar is generated from `includes/cached_menu.php` ("AUTO-GENERATED, DO NOT EDIT") by Super Admin > Global Menu Editor (table `global_nav_menu`). To add the hub link: Add Item, scope Specific Role = Admin, type Link, label `Where to?`, URL `/admin/hub.php`, icon `bi-compass`, then drag under Dashboard. "Management" is only a header label; new items appear at the bottom first. The owner was about to do this (not confirmed done).

### 3.3 Mobile app: decisions
- One native Flutter app on Google Play for all schools, talking to a JSON API that uses each school's own database (not a WebView).
- User enters the school code; the app re-brands instantly (name, logo, colour). Android cannot change the launcher name/icon per school (fixed at build). Offer an optional home-screen shortcut with the school's logo/name instead. Separate per-school builds are NOT recommended (Play Store spam risk).
- Roles share screens. Server returns capabilities + scope per user; the app builds menus from capabilities.
- Full blueprint (architecture diagram, role matrix, endpoint catalogue, tables, Flutter structure, push, security, phases, risks):
  - Owner's link: https://claude.ai/code/artifact/be522446-bb52-4429-b5dc-0176271e655c
  - Link returned when the doc was created: https://claude.ai/artifact/QW6VQc8hTQVoXra9wxqZjh
  (same document; use whichever opens).
- Blueprint corrections made since writing: the school code is the school's SUBDOMAIN for now (no `app_code` column yet); colour comes from a separate public `GET /branding` call on the school address (the global lookup cannot read the school's settings without opening its database).

### 3.4 Mobile API Part 1 (delivered, partly tested)
Location: `public_html/api/v1/`. No existing file changed.

Files: `.htaccess` (routes to index.php, keeps Authorization header), `index.php` (router), `lib/bootstrap.php` (JSON helpers, DB connect with retry, school resolution from subdomain, rate limiter), `lib/capabilities.php` (role -> capabilities and scope; the one place to edit permissions), `lib/auth.php` (bearer tokens, profile builder), `endpoints/` (health, lookup, branding, login, logout, me, setup_status, devices), `tester.html` (phone test page; DELETE when finished), `PART1_MANIFEST.txt`.

Endpoints:
- `GET /api/v1/health`
- `GET /api/v1/schools/lookup?code=<subdomain>` (public, rate limited)
- `GET /api/v1/branding` (school address, public)
- `POST /api/v1/auth/login` {login_id, password, device_name, device_id} (staff by username/email/phone; parents by email/phone; students by reg_number; same lockout as website: 5 failures per 15 minutes)
- `POST /api/v1/auth/logout` {all?}
- `GET /api/v1/me`, `GET /api/v1/setup-status`, `POST /api/v1/devices`

Tables created automatically on first use (no SQL to run): `api_tokens`, `api_devices`, `api_rate_limits` (school DB); `api_rate_limits` (global DB, for lookup).

Token: random `rcl_...`, only its SHA-256 hash is stored, 30 days sliding expiry. Response format: `{ok:true,data}` or `{ok:false,error:{code,message}}`.

Why the API does NOT include `includes/config.php`: that file starts a session and sends redirect headers for unknown/suspended/expired schools, which is wrong for JSON. The API has its own bootstrap that reads `secure_config.php` (one level above public_html) for the global DB credentials.

Test status:
- Verified locally: PHP syntax on all files; router, 404/405, missing-token 401, validation 422.
- Verified by the owner on the live server (screenshots, school code `ahs`): Health and Lookup return the school (name "Ahsais Academy", logo URL, api_base `https://ahs.recordly.ng/api/v1/`). The owner reports "everything works" after testing on the correct address.
- (Superseded: the app was tested live in Parts 2 and 3.) Earlier note: login for staff, parent and student; Me; Setup status; Logout; 5-failure lockout; devices. Please test these with `https://ahs.recordly.ng/api/v1/tester.html` and note results.
- Gotcha found: the tester must be opened on the school's own subdomain from the lookup (`ahs.recordly.ng`). Opening it on `ahsais.recordly.ng` returned "school not found" because the tenant's subdomain is `ahs`. If `ahsais.recordly.ng` is also a working website address, check how the platform maps it (it may be an alias) and adjust `api_subdomain()`/`api_school()` accordingly.

## 4. Next steps (in order)

1. Confirm Part 4 on the live server (see section 0b).
2. (Done in Parts 5, 6, 7) Part 5: own payslips (`staff/my_salary.php`, tables `payroll`, `payroll_deductions`, `teacher_salary`), staff attendance (`staff/staff_smart_attendance.php`, `staff/manual_attendance.php`, `staff/attendance_records.php`), leave requests (`staff/leave_request.php`, table `staff_leaves`). Read those files first and copy their rules.
3. Part 6: bursar features. Part 7: admin features. Part 8: push, offline, Hausa, Play Store (package name e.g. `ng.recordly.app`, to be confirmed). Part 9: parent and student features.
4. Optional later: add the hub link to the sidebar (if not done), extend the setup guard to more pages, add a short `app_code` column to `tenants`.

## 5. Open questions for the owner

- Should parents pay fees inside the app (Paystack mobile flow) or only upload a bank receipt in v1?
- Languages at launch: English only, or English and Hausa?
- Do students get their own login in v1 (they are minors; check Google Families policy at publication)?
- Package name and Play Console account to publish under.
- Which plans may use the app (all, or paid only; trial schools currently allowed).
- Custom role names in schools: how should they map to capabilities (currently only the 11 standard roles do)?

## 6. Known issues not fixable in code
- "Access denied for user kainuwa_global" in logs: the DB password in `secure_config.php` does not match cPanel's. Fix in cPanel.
- Live-server testing of every delivered feature is on the owner's side; nothing above was run against the real databases except what is stated in 3.4.

## 7. Useful facts about the codebase
- Login logic: `login.php` (staff -> parents -> students; lockout via `login_attempts`; phone matching on the last 10 digits).
- Roles: `users` + `user_roles` + `roles` (priority), plus a legacy `users.roles` column; standard roles: admin, head_teacher, ict_officer, store_keeper, bursar, driver, security, librarian, teacher, student, parent.
- Teacher scope: `teacher_assignments` per session and term; head teacher scope: `head_teacher_assignments` (user_id, section_id); parent children: `parent_students`.
- `tenants` columns seen: school_name, subdomain, db_name, db_user, db_pass, status (active/suspended/expired), plan_slug, subscription_expires, is_trial, logo, logo_synced_at, admin_username/email/phone.
- School logos live in the shared `public_html/assets/img/logo_<uniqid>.<ext>`; passports in `/uploads/passports/`.
- Tenant pages use compiled `/assets/css/tailwind.min.css` (some shades are missing, so new UI uses scoped inline CSS); super admin pages load Tailwind from the CDN and Font Awesome 6.

## 8. UI redesign and admin plan (added 2026-12-01)

### 8.1 UI redesign (done)
Redesigns 1 to 6 are applied and built by the owner (new theme, splash and welcome, school lookup and sign-in, home with bottom bar, every screen restyled, modern selection controls). Rules and the widget kit are in `RECORDLY_UI_GUIDE.md`. Never use `DropdownButtonFormField`; use `PickField`.

### 8.2 Current focus: the admin role
Decision by the owner: finish the admin screens first because the other roles reuse them. Order: school settings (general, SMS and the rest of the admin settings), then students (list, edit, bulk upload, promotion and the status actions).
- Plan with steps, endpoints, screens, rules to copy and open questions: `docs/ADMIN_PLAN.md`.
- Facts read from the website code (settings pages, tables, student rules): `docs/WEBSITE_ADMIN_MAP.md`.
- Source used: the owner's cPanel backup `m-files-20261130-034130.zip` and `db_schema_4.sql`. WARNING: that backup contains only Part 1 of `api/v1`; the live server has Parts 2 to 8b. Base API work on the owner's `v1.zip`, never overwrite the live `api/v1` with the backup.

### 8.3 Progress (update after every delivery)
| Step | What | Status |
|---|---|---|
| A0 | Settings foundation: capabilities, audit table, settings hub | Built and confirmed by owner |
| A1 | General settings | Built and confirmed by owner |
| A2 | Logo and signature upload | Built and confirmed by owner |
| A3 | Session and term | Delivered, awaiting owner test |
| A4 | Sections, classes, subjects | Delivered 2026-12-01, awaiting owner test |
| A5 | SMS settings | Delivered 2026-12-01, awaiting owner test |
| A6 | Payroll rules | Delivered 2026-12-01, awaiting owner test |
| A7 | Holidays and attendance locations | Not started |
| A8 | Appearance | Not started |
| A9 | Payment settings (masked) | Not started, needs owner decision |
| A10 | Announcements | Not started |
| B1 to B7 | Students: list, edit, add, bulk upload, promotion, status actions, photos and logins | Not started |

### 8.4 Next action
Owner decisions (2026-12-01): start with general settings; payment gateway keys are ALSO entered in the app (accept on write, never return values, show has_value); all settings admin-only; `file_picker` added; bulk upload max 500 rows. A0, A1, A2 delivered (Recordly_API_A1.zip, Recordly_App_A1.zip). A0-A2 confirmed built by owner. A3 (session and term) delivered; delete is allowed only for empty sessions/periods (website still wipes data). A4 (sections, classes, subjects) delivered. A5 (SMS settings) delivered. A6 (payroll rules) delivered. Next: A7 holidays and attendance locations after the owner's A3-A6 tests.

