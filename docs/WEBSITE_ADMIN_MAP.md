# Recordly Website: Admin Map (facts read from the code, 2026-12-01)

Source: the owner's cPanel backup `m-files-20261130-034130.zip` (main website, 2,274 files, about 50 MB) and `db_schema_4.sql`.
Purpose: give every future session the exact rules of the web admin so the mobile app copies them instead of guessing.
Everything below was read from the code. Nothing was run against a live database.

## 1. Layout of the website (what matters for the app)

| Folder | What it is |
|---|---|
| `admin/` (56 files) | Admin pages: staff, classes, sections, subjects, sessions, holidays, locations, fees, SMS, loans, leaves, notifications, PINs |
| `admin/settings/` (10 files) | `settings.php` (general), `sms_settings.php`, `payment_settings.php`, `email_settings.php`, `theme_settings.php`, `pwa_settings.php`, `voice_settings.php`, `microsite_settings.php`, `microsite_pages.php`, `microsite_gallery.php` |
| `admin/hub.php` | The admin menu, grouped: Students, Fees & Money, Staff & Payroll, Classes & Timetable, Exams & Results, Messages & SMS, Facilities. This is the master list of admin features |
| `manage-students/` (36 files) | Student list, add, bulk upload, edit, promote, graduate, alumni, left, restore, passports, logins, prefects, scores, report sheets |
| `finance/` (26 files) | Fees, receipts, debtors, expenses, payroll, loans, admissions |
| `includes/` | `config.php`, `auth.php`, `permissions_config.php` (feature map per plan), `sms_helper.php`, `prerequisites.php`, `db_schema.sql` |
| `api/v1/` | Mobile API. NOTE: this backup only contains Part 1 (health, lookup, branding, login, logout, me, setup-status, devices). The live server has Parts 2 to 8b from the separate `v1.zip`. Never overwrite the live `api/v1` with this backup |
| `super_admin/` | Platform owner pages (schools, plans, SMS bundles, global SMS provider). Not for the school app |

Other role folders: `teacher/`, `staff/`, `parent/`, `student/`, `bursar/`, `head_teacher/`, `ict/`, `security/`, `hostel/`, `transport/`, `library/`, `inventory/`, `result/`, `exams/`, `timetable/`, `academics/`, `curriculum/`, `lessons/`, `hr/`, `microsite/`.

Libraries bundled (ignore): `htmlpurifier/`, `phpqrcode/`, `PHPWord/`, `tcpdf/`, `PHPMailer/`.

Web security pattern: each admin page starts with `if (!in_array('admin', $_SESSION['roles'] ?? []))` then redirects to login. The API must re-check this server-side through `api_require_cap` (see `api/v1/lib/capabilities.php`).

## 2. School settings (one row in `settings`, id usually 1)

### 2.1 General settings: `admin/settings/settings.php`
Saved in one UPDATE inside a transaction. Fields (form name = column):

| Group | Fields |
|---|---|
| School profile | `school_name`, `school_motto`, `school_address`, `school_type`, `school_prefix`, `logo` (image upload), `school_signature` (image upload). Uploads accept jpg, jpeg, png, gif, webp and are saved in `assets/img/` as `logo_<uniqid>.<ext>` and `signature_<uniqid>.<ext>` |
| Assessment | `assessment_type` (default `Test + Exam`), `max_ca1`, `max_ca2`, `max_exam` (nullable ints) |
| Academic period | `academic_period_type` (enum Term, Month, Hijri), `period_nomenclature` (text, default Term), `current_session` (sessions.id), `current_term` (terms.id) |
| Attendance rules | `official_start_time` (08:00), `official_end_time` (16:00), `late_arrival_cutoff` (08:15), `working_days` (comma list of monday..sunday) |
| Location | `school_latitude`, `school_longitude`, `allowed_radius` (metres, default 100), `attendance_mode` (default `standard`) |
| Switches | `otp_enabled`, `allow_loan`, `login_restriction` |

Side effects to copy exactly:
- Saving `current_session` runs `UPDATE sessions SET is_current = 0` then sets `is_current = 1` for the chosen session. High impact: show a confirmation.
- Terms are loaded by session (`terms.session_id`); the term list must follow the chosen session.
- Empty `max_*` and `current_*` values become NULL.
- Web quirk: working days arrive as an array; unchecked boxes are missing, so an empty list means "no working days".

Other `settings` columns used elsewhere: `theme_color` (7 chars, default `#4a6bff`), `pwa_enabled`, `pwa_app_name`, `pwa_short_name`, `pwa_icon`, `pwa_bg_color`, `pwa_theme_color`, `pwa_offline_msg`, `pwa_delay_seconds`, `pwa_reappear_minutes`, `maintenance_mode`, `maintenance_bypass_token`, `bulk_transfer_provider` (flutterwave or paystack), `duty_roster_frequency` (daily, weekly, monthly), and the payroll deduction fields `late_arrival_fee`, `late_arrival_deduction_type`, `absenteeism_fee`, `absenteeism_deduction_type`, `misconduct_fee`, `misconduct_deduction_type` (type enum: amount, percentage).

### 2.2 SMS settings: `admin/settings/sms_settings.php`
- Table `sms_settings` (row id = 1): `sms_sender_name` (varchar 11), `sms_forcednd` (tinyint), plus `sms_api_url`, `sms_api_key`, `sms_balance`, `sms_last_checked`. The API url and key are platform secrets (super admin). NEVER send them to the phone.
- Balance comes from the global database: `tenants.sms_unit_balance` for `SCHOOL_ID`.
- Save rule: sender name, spaces ignored, must be 11 characters or fewer and alphanumeric; empty is allowed. Upsert with `INSERT ... ON DUPLICATE KEY UPDATE` (a plain UPDATE would lose the row).
- DND: `sms_forcednd` on means messages are sent with the DND route (costs more units; default ON).
- Test SMS: `SmsHelper::sendSMS($phone, "Test SMS connection successful from <school>")`; the result tells how many units were deducted. Error text from `getLastError()`.
- Buying units, sending bulk SMS and history are separate pages (`buy_sms_units.php`, `send_bulk_sms.php`, `sms_history.php`).

### 2.3 Payment settings: `admin/settings/payment_settings.php`
- Tables: `payment_methods` (id, method_type paystack, flutterwave or bank, is_active), `paystack_methods` (public_key, secret_key, email), `flutterwave_methods` (public_key, secret_key, encryption_key), `bank_transfer_methods` (bank_name, account_number, account_name, iban, swift_code).
- One gateway per type; toggle active; delete removes both rows in a transaction; bulk transfer provider is `settings.bulk_transfer_provider`.
- SECURITY: secret and encryption keys. The app must show them masked and let the admin replace them, never return them in an API response. Decision for the owner: manage gateways on the phone (bank details and the active toggle only), or keep key entry on the website.

### 2.4 Theme: `theme_settings.php`
Saves `settings.theme_color` (hex). It can extract colours from the logo. The app already reads this colour as the school colour (`branding` endpoint), so changing it changes the app's theme.

### 2.5 Web-only for now (not for the app)
`email_settings.php` (test email only), `pwa_settings.php` (installable web app), `voice_settings.php` (per-user table `user_voice_settings`), `microsite_settings.php` (74 KB), `microsite_pages.php`, `microsite_gallery.php` (public school website builder). They are browser features and make no sense on a phone.

## 3. Academic set-up pages (the other admin settings)

| Page | Tables | Notes |
|---|---|---|
| `manage_session_term.php` | `sessions` (name, start_date, end_date, is_current), `terms` (name, start_date, end_date, status active or completed, session_id), `settings` | POST `action`, CSRF protected |
| `manage_sections.php` | `sections` | add_section, edit_section |
| `manage_classes.php` | `classes`, `sections`, `students`, `users`, `user_roles` | add_class (supports bulk), edit_class; it also reads `users` and `user_roles` (probably the class teacher; confirm by reading the page before building) |
| `manage_subjects.php` | `subjects`, `classes`, `sections`, `subject_frequency`, `teacher_assignments`, `timetable_entries` | master subject list per class |
| `manage_holidays.php` | `holidays`, `sessions`, `terms` | actions add_holiday, edit_holiday, delete_holiday |
| `manage_locations.php` | `school_locations`, `settings` | staff sign-in places; uses latitude, longitude and radius |
| `deductions_settings.php` | `settings` | late, absence and misconduct deduction fee and type |
| `salary_levels.php` | `salary_levels`, `users` | step 1 of payroll |
| `fee_management.php` | `section_term_fees`, `sections`, `sessions`, `terms` | fee structure by section and term (the app already reads it) |
| `manage_notifications.php` | `broadcasts`, `broadcast_reads`, `classes`, `students`, `parents`, `roles`, `users`, `user_roles` | announcements to roles or classes |
| `pin_management.php` | `pin_tokens`, `students`, `sessions`, `terms` | result checking PINs |

## 4. Students: `manage-students/`

### 4.1 Table `students`
Columns: id, reg_number (varchar 20), name, class_id, admission_session_id, admission_term_id, address, contact, dob, passport, permanent_status, local_government_area, state_of_origin, nationality, tribe, gender, last_school_attended, sickness, parent_name, parent_phone, parent_occupation, declaration_name, declaration_sign, password, password_reset_token, is_active, graduation_year, is_new_promotion, promotion_date, student_type, `status` (enum active, graduated, left, trash), graduated_session_id, graduated_term_id, left_session_id, reason_for_leaving, date_left, left_term_id.
Related: `student_session_history` (student_id, class_id, session_id, status; unique per student and session), `promotion_history` (student_id, from_class_id, to_class_id, session_id, term_id, promotion_date, promoted_by), `parent_students` (parent link).

### 4.2 Rules in `manage_students.php` (copy these)
- List: search by name or reg number (LIKE), tab per class, filter by session (view_session_id).
- Edit (batch, `edit_students`): per student updates name, address, contact, dob, student_type, gender. Rows with an empty name are skipped. Transaction.
- Add (`add_students`): one student per line `name, address, contact, dob, type`. Inputs: class, default type (default `regular`), intake status `new` or `existing`. `new` stamps `admission_session_id` and `admission_term_id` with the current ones (this drives admission fee logic); `existing` stores NULL.
- Registration number: after insert, `reg_number = school_prefix + '00' + sprintf('%03d', id)`; prefix is `settings.school_prefix`, fallback `SCH`. Example: `AHSAIS00123`.
- Every new student also gets a `student_session_history` row for the current session with status active.
- Bulk upload (`upload_csv`): CSV only. Columns: Name, Address, Contact, DOB (YYYY-MM-DD), Type. The header row is skipped when the first cell is "name". Blank type uses the form default. The template is `download_student_template.php` (samples: regular and scholarship). Same intake logic. Whole file is one transaction: any database error rolls back everything.
- Known weaknesses of the web version (improve in the app and API): no duplicate detection, no date validation (DOB is stored as typed), no per-row error report, no preview, gender not in the template, contact not validated, one bad row can lose the whole batch.
- Delete is a soft delete: `students.status = 'trash'` and the same in `student_session_history`. Restore is `restore_students.php`.
- Export: selected students or a whole class to CSV (reg_number, name, address, dob, contact, gender, student_type, class).

### 4.3 Promotion: `promote_students.php` (admin only, CSRF protected)
- Reads `settings.current_session` and `current_term`; finds the next session by `start_date`.
- Inputs: from class, to class, mode `now` (mid-session, same session) or `rollover` (end of year, next session; refused if the next session does not exist), and the selected students.
- Per student, in one transaction: `UPDATE students SET class_id, status='active', is_new_promotion=TRUE, promotion_date=NOW()`; INSERT into `promotion_history` (with current term and `promoted_by`); upsert `student_session_history` (unique key `unique_student_session` on student_id + session_id; class and status for the target session).
- Related pages: `graduate_students.php` (status graduated, graduated_session_id, graduation_year), `alumni.php`, `left_students.php` (status left, reason, date_left), `restore_students.php`, `promotion_history.php`.

### 4.4 Other student pages (later)
`manage_passports.php`, `upload_passport.php` (photos in `/uploads/passports/`), `manage_student_logins.php` (create or reset logins), `manage_parents.php` (admin), `manage_prefects.php`, `student_overview.php`, `students_attendance*.php`, `ict/id_cards.php`.

## 5. Mobile API conventions to follow (from `api/v1`)
- One file per endpoint in `api/v1/endpoints/`, routed by `api/v1/index.php`; guard `if (!defined('RCL_API')) { exit; }`.
- Auth: Bearer token; `api_require_cap($me, 'capability')`. Capabilities live in ONE place, `lib/capabilities.php`; admin currently has the big list (no settings capabilities yet).
- Self-creating tables (no SQL for the owner to run) for anything new.
- Replies: `api_ok($data)` gives `{ok:true,data:...}`; errors: `api_fail(status, code, message)`. Money in naira numbers. Dates `YYYY-MM-DD`.
- The app builds its menu from capability names (`home_screen.dart` `_tilesFor` and `_screenFor`).

## A3 notes (sessions and terms)
- `terms.status` is enum active|completed in db_schema.sql; the website form also offers "inactive", so the app offers only active and completed.
- The website deletes a session or term together with fees, payments, subjects, report sheets and more. The app refuses to delete when any table with session_id or term_id has rows (looked up from information_schema) and says which tables; deleting such data stays on the website.
- Setting a session active uses its first term unless a term is chosen (the website always uses the first).

## A4 notes (sections, classes, subjects)
- Section name must be unique (web relies on a DB error); delete refused while it has classes. `sections.fee_amount` is NOT NULL without default in db_schema.sql; the API inserts without it and retries with 0 if the database insists.
- Class: section required; optional active teacher (role teacher). Bulk arms create "<name> <arm>" and skip existing names in the same section. Web delete rule: refuse when students exist; the app refuses when ANY table with class_id has rows (students, subjects, assignments...).
- Subjects: one subject per class by name (term_id kept only to satisfy the FK, set to the current term). Add = "sync" to many classes. The web "merge duplicates" tool is NOT in the app. Delete removes teacher_assignments, subject_frequency, timetable_entries and timetable rows (web rule) but is refused when scores, exams or other tables use the subject (the web leaves orphan scores).

## A5 notes (SMS settings)
- Sender name saved without spaces (a sender ID cannot contain spaces); web validation: at most 11 alphanumeric characters. Upsert on sms_settings id 1.
- Balance comes from the global tenants.sms_unit_balance. Provider URL and API key live in the GLOBAL sms_settings table and never reach the phone.
- Test SMS uses includes/sms_helper.php (SmsHelper) from the API: rate limited to 5 per 10 minutes per admin, costs 1 unit (DND off) or 2 (DND on) per page, logged in sms_unit_usage_log by the helper.
- Buying units stays on the website (payment redirect + callback). The app shows a copyable link because url_launcher is not installed.

## A6 notes (payroll rules)
- Deductions live in settings: late_arrival_fee/_deduction_type, absenteeism_fee/_deduction_type, misconduct_fee/_deduction_type (type amount|percentage). finance/payroll_processing.php multiplies the value by the number of events in the month; percentage means percent of the staff member's base salary. The web page updates `WHERE id = 1`; the API uses the real settings row id. The app also rejects negative values and percentages over 100.
- salary_levels: level_name unique, base_amount > 0; delete refused while users.salary_level_id points at it (same as web). The late cutoff time is edited in General settings, shown read-only here.
