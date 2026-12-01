# Recordly: Admin Role Plan (settings first, then students)

Written 2026-12-01. Owner: Usama (Elguduwis). Read `RECORDLY_HANDOVER.md` first, then `docs/WEBSITE_ADMIN_MAP.md` (facts about the website) and `RECORDLY_UI_GUIDE.md` (design system).

## 0. Why admin first

The admin screens are the hardest because they hold the most rules. Teachers, bursars, head teachers and ICT officers use subsets of the same screens and the same API calls, only with a smaller capability list. So every admin feature is built once, with its capability name, and other roles get it later by adding that capability to their list in `api/v1/lib/capabilities.php`. No second implementation.

## 1. Working rules for this plan (from the owner's Fast Delivery Guide)

1. Files first, talk second. Each step ends with ZIPs the owner can extract and build.
2. One step at a time. Stop after each delivery and wait for the owner's build or test result.
3. The website is the source of truth for rules. Read the web page first, copy its validation and side effects, then add mobile-friendly improvements (preview, clearer errors) that do not change the rules.
4. Two ZIPs per step: `Recordly_API_<step>.zip` (extract into `public_html`, paths start with `api/v1/`) and `Recordly_App_<step>.zip` (extract at the repo root, paths start with `lib/`). Plus a short manifest in each.
5. No new packages unless unavoidable. No emojis in UI text. English only for now.
6. Never claim code was compiled or run when it was not. The assistant has no Flutter, no PHP server and no database. State "structurally checked" (brackets, `php -l` if PHP is present, imports) and let the owner test.
7. Secrets never reach the phone: gateway secret keys, SMS API key and URL, database passwords.

## 2. Architecture decisions

### 2.1 API (`public_html/api/v1`)
- New endpoint files in `endpoints/`, registered in `index.php` exactly like the existing ones (read an existing endpoint such as `admin_summary.php` and the router first).
- New capabilities in `lib/capabilities.php`, admin only at first:
  `settings.view`, `settings.manage`, `academics.manage` (sessions, terms, sections, classes, subjects, holidays, locations), `sms.manage`, `payments.manage`, `students.manage` (edit, trash, restore), `students.bulk`, `students.promote`.
- Each write endpoint re-checks the capability, validates input exactly as the web page does, uses a transaction when it touches more than one table, and writes an audit row.
- Audit: a self-creating table `api_audit_log` (id, user_id, action, target, details JSON, ip, created_at). Created on first use like `api_tokens`. Every settings change and every bulk student action logs one row.
- Responses stay `{ok, data}`; errors use `api_fail` with a clear message the app can show as is.
- Settings read endpoints return only safe fields. Secret columns are returned as `has_value: true/false`, never the value.

### 2.2 App (`lib/`)
- New admin area opened from a Home tile "School settings" (capability `settings.view`) and later "Students" (`students.view` already exists). Wire in `home_screen.dart` through `_tilesFor` and `_screenFor`.
- Settings hub screen: grouped cards (School profile, Academic, Attendance, SMS, Payroll rules, Appearance, ...), each opening its own screen. Build it from the same `AccentIcon` and card kit.
- New shared widgets (add to `widgets.dart`): `SettingsGroup` (titled card of rows), `SwitchRow`, `ValueRow` (label and value, tap to edit), `TimeField`, `DayChips` (working days), `ColorPickerRow`. Use `PickField` for every choice. Never `DropdownButtonFormField`.
- Forms: load, edit in place, one Save button that is disabled until something changed; confirm dialogs for high-impact changes; unsaved-changes prompt with `PopScope` (copy the pattern in `scores_screen.dart`).
- Online only. Settings and student administration are not queued offline (an offline queue for rare, high-impact changes would hide failures). Show the existing offline banner and disable Save while offline.
- Reads go through `cachedGet` so screens open instantly and refresh when the network is back.

## 3. Phase A: School settings

Each step is one API ZIP and one app ZIP. Status column is for the next sessions to update.

| Step | Feature | Web source | API endpoints (new) | App screens | Status |
|---|---|---|---|---|---|
| A0 | Foundation: capabilities, audit table, settings hub screen, shared settings widgets | `permissions_config.php`, `hub.php` | none (caps only) | `settings_hub_screen.dart`, widgets | Built and confirmed by owner |
| A1 | General settings | `admin/settings/settings.php` | `GET settings/general`, `POST settings/general` | `settings_general_screen.dart` (profile, assessment, period, attendance rules, switches) | Built and confirmed by owner |
| A2 | Logo and signature upload | same page | `POST settings/image` (multipart: kind logo or signature) | in A1 screen with image picker | Built and confirmed by owner |
| A3 | Session and term | `manage_session_term.php` | `GET academics/sessions`, `POST academics/session`, `POST academics/term`, `POST academics/current` | `settings_sessions_screen.dart` | Delivered, awaiting owner test |
| A4 | Sections, classes, subjects | `manage_sections.php`, `manage_classes.php`, `manage_subjects.php` | `GET/POST academics/sections`, `.../classes`, `.../subjects` | three list and form screens | Delivered 2026-12-01, awaiting owner test |
| A5 | SMS settings | `admin/settings/sms_settings.php` | `GET sms/settings` (sender, DND, balance), `POST sms/settings`, `POST sms/test` | `settings_sms_screen.dart` | Delivered 2026-12-01, awaiting owner test |
| A6 | Payroll rules | `deductions_settings.php`, `salary_levels.php` | `GET/POST payroll/deductions`, `GET/POST payroll/levels` | two screens | Delivered 2026-12-01, awaiting owner test |
| A7 | Holidays and attendance locations | `manage_holidays.php`, `manage_locations.php` | `GET/POST academics/holidays`, `GET/POST attendance/locations` | two screens (location uses phone GPS to fill latitude and longitude) | Not started |
| A8 | Appearance | `theme_settings.php` | `GET/POST settings/theme` | colour picker row in the hub | Not started |
| A9 | Payment settings (keys entered in app, never returned) | `payment_settings.php` | `GET payments/methods` (no secrets), `POST payments/toggle`, bank details edit | `settings_payments_screen.dart` | Not started, owner decided: keys also entered in app |
| A10 | Announcements | `manage_notifications.php` | `GET/POST announcements` | announcements screen (push already exists) | Not started |

Order rationale: A1 and A3 first because every other feature reads the current session and term. A5 early because SMS is the most requested setting. A9 last because it carries the most risk.

### Rules to copy per step (details in the website map, section 2 and 3)
- A1: saving `current_session` flips `sessions.is_current`; terms follow the chosen session; empty max scores become NULL; image types jpg, jpeg, png, gif, webp only; limit file size on the phone before upload; changing `school_prefix` affects only new registration numbers (warn). Changing `assessment_type` or `max_*` after scores exist can invalidate totals: show a warning with the number of existing score rows (read-only check).
- A3: do not allow deleting a session or term that has data; mirror the web page's checks (read `manage_session_term.php` actions fully before coding).
- A5: sender name 11 characters or fewer, alphanumeric, spaces ignored; upsert on id 1; balance from `tenants.sms_unit_balance`; test SMS shows units used. Buying units stays on the website (payment flow); the app shows a button that opens the web page.
- A9: never return keys; accept new keys on write only if the owner approves Q2.

## 4. Phase B: Students

| Step | Feature | Web source | API endpoints (new) | App screens | Status |
|---|---|---|---|---|---|
| B1 | Student list and profile | `manage_students.php`, `view_student.php` | `GET students` (search, class, session, status, page), `GET students/{id}` | `students_screen.dart` (class chips, search, counts), `student_profile_screen.dart` | Not started |
| B2 | Edit student (one and quick batch) | `edit_students` handler | `POST students/update` | edit form screen; batch edit by class | Not started |
| B3 | Add students (single and paste) | `add_students` handler | `POST students/add` | add screen with class, type, intake status; shows generated registration numbers | Not started |
| B4 | Bulk upload (CSV) | `upload_csv` handler, `download_student_template.php` | `POST students/bulk/preview`, `POST students/bulk/commit` | upload wizard: pick file, preview, fix, commit; template share | Not started |
| B5 | Promotion | `promote_students.php` | `GET promotion/preview`, `POST promotion/run` | promotion wizard: from class, to class, mode, select students, confirm, result | Not started |
| B6 | Graduate, left, trash, restore, alumni | `graduate_students.php`, `left_students.php`, `restore_students.php`, `alumni.php` | `POST students/status`, `GET students?status=` | status actions on the list and profile; trash and left tabs | Not started |
| B7 | Photos, logins, parents | `manage_passports.php`, `manage_student_logins.php`, `manage_parents.php` | later | later | Not started |

### B4 Bulk upload design (improves the web version, same rules)
- Accept the web CSV (columns Name, Address, Contact, DOB (YYYY-MM-DD), Type) and also pasted lines. Optional extra column Gender.
- Two-step: `preview` parses and validates without writing and returns per-row results: ok, warning (possible duplicate: same name and date of birth in the same class), error (empty name, bad date, bad type). `commit` saves only the rows the admin accepted, in one transaction, and returns the generated registration numbers.
- Validation: name required; DOB must be a real date and not in the future; student type one of the types in use (default `regular`; the web also uses `scholarship`); contact normalised to digits; maximum rows per file (propose 500).
- Same intake logic as the web: `new` stamps admission session and term; `existing` stores NULL. Same registration number rule (`school_prefix` + `00` + id padded to 3). Same `student_session_history` row.
- Phone side: file picker for CSV (needs the `file_picker` package; ask the owner before adding it) or paste; show the result list with a retry for failed rows.

### B5 Promotion design (same rules as the web)
- Preview shows each student, class and anything unusual (already promoted this session, status not active). Server resolves the target session: `now` uses the current session; `rollover` uses the next session by `start_date` and refuses when none exists.
- Run: one transaction; per student update `students` (class_id, status active, is_new_promotion, promotion_date), insert `promotion_history` with the current term and the admin's id, upsert `student_session_history`. Report counts and failures.
- Safety: always show "From X to Y, N students, mode" on a final confirm; keep an undo note (the history table has the old class, so a later "undo last promotion" step is possible).

## 5. Phase C: the rest of the admin hub (later)
Staff accounts and roles, fees set-up (levies, assign fees), payroll runs and loans, report sheets and report settings, timetable and assignments, CBT, SMS sending and history, facilities (hostel, transport, library, store, gate), ID cards, certificates. Use `admin/hub.php` as the checklist. Each gets the same two-ZIP treatment.

## 6. Owner decisions (answered 2026-12-01: start with general settings; keys also in app; admin only; file_picker yes; 500 rows). Original questions:
1. Order: start with A0 and A1 (**yes**), or SMS first?
2. Payment gateways on the phone: **view and toggle only; keys stay on the website**, or allow entering keys on the phone?
3. Allow the head teacher or ICT officer to use any settings screen? **Admin only for now.**
4. Bulk upload on the phone: add the `file_picker` package for CSV (**yes**), or paste-only?
5. Should every settings change notify the admin by push? **No, audit log only.**
6. Student limits per batch: 500 rows (**default**).
7. Should the app block saving the general settings when a score entry period is open? **No, warn only.**

## 7. Definition of done for each step
- API: capability added, input validation matches the web page, transaction where needed, audit row written, no secret in any response, `php -l` clean when PHP is available, manifest lists files and tables.
- App: screen follows the UI guide, uses `PickField`, handles loading, empty, error and offline states, confirms high-impact changes, no logic copied from other screens, bracket and import check done.
- Docs: this table's Status updated, `RECORDLY_HANDOVER.md` section 8 progress line updated, any new rule added to `WEBSITE_ADMIN_MAP.md`.
- Honest report: created, structurally checked, compiled, executed, tested on a device (say which).

## 8. Risks
- The backup's `api/v1` is older than the live one. Always base API work on the owner's latest `v1.zip` (Parts 1 to 8b), never on the website backup.
- Settings changes affect the whole school immediately (current session, prefix, assessment maxima). Use confirmations and the audit log.
- Bulk and promotion actions are hard to undo. Preview, confirm, transaction, history table.
- Web quirk: some pages call `session_start()` themselves and some rely on `includes/auth.php`; the API does not use PHP sessions, so never copy session code.
- File uploads on shared hosting have size limits (`post_max_size`); validate on the phone and return a clear error.
- Without a compiler in the assistant's environment, any new Dart or PHP can contain an error the checks miss; deliver small steps so a failed build is easy to fix.
