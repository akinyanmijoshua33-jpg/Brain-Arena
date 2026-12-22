🧠 Brain Arena

Learn. Practise. Compete. Improve.

Brain Arena is an educational learning platform designed to help students improve their knowledge through interactive quizzes, subject-based practice, instant scoring and easy-to-understand explanations.

🚀 Visit Brain Arena: https://unrivaled-marshmallow-303273.netlify.app/

Features

- Interactive quizzes
- Subject-based learning
- Instant results and scoring
- Clear explanations
- Free and premium learning options

Start learning today! Brain Arena — rebuilt package

This rebuild includes a static site, 30 questions each for English, Mathematics, Biology, Chemistry and Physics, explanations, payment form with receipt upload, admin review UI, 14-day approval records, and Supabase Edge Functions for admin and student email notifications.

## Before real payments: required setup
A static ZIP alone cannot safely approve transactions or send emails. Do these steps once in the existing Supabase project:

1. In `app.js`, replace `PASTE_YOUR_SUPABASE_PUBLISHABLE_KEY_HERE` with your Supabase **publishable** key. Never put a service-role/secret key in the website.
2. In Supabase SQL Editor, run all of `supabase/setup.sql`.
3. In Supabase Authentication → Users, create an admin user with email `akinyanmijoshua531@gmail.com` and a strong password.
4. Deploy `supabase/functions/notify-payment` and `supabase/functions/admin-review` to your Supabase project.
5. Set Edge Function secrets: `SUPABASE_URL=https://wgticiijleeurkhoztlf.supabase.co`, `SUPABASE_ANON_KEY` (your publishable/anon key), `SUPABASE_SERVICE_ROLE_KEY` (secret kept server-side only), `ADMIN_EMAIL=akinyanmijoshua531@gmail.com`, `RESEND_API_KEY` (from Resend), and `EMAIL_FROM` (sender verified with Resend).
6. Upload the **contents** of this folder to Netlify so `index.html` is at the site root.

## What it does
- Start practising → choose subject; if no active local premium period, payment page opens when a subject is selected.
- Shows OPay account 9021669942, account name Joshua Jesuliho Akinyanmi, and call/WhatsApp support +2347042320940.
- Payment form requires name, email, reference, date/time and receipt (image/PDF, max 5 MB). Success/error text displays on the page, including actual Supabase errors.
- Admin signs in with Supabase Auth, views pending requests and private receipt links, then approves/rejects. Approval writes a 14-day record and sends the student an email if Resend is configured.
- Quiz has 30 shuffled questions per subject with explanations and local result history; quiz results can also be stored in Supabase.

## Important limitation to finish before production
The current quiz lock reads a local browser access record, so it is not yet a tamper-proof premium gate or cross-device login system. The admin approval function writes the correct 14-day access record, but the student access-check/login flow needs to be connected to that record for secure production access. The email alert is not live until the Edge Functions and Resend secrets are configured. Test with a non-payment test reference first.

 
## Past Questions (new)

- Open `past-questions.html` from the home page.
- Students can create an account or sign in with Supabase Auth.
- The page loads available sets from the Supabase question catalog.
- Each available set contains exactly 80 distinct published questions.
- Students choose Foundation, Intermediate or Advanced difficulty.
- Correct answers and explanations are returned only after a student submits an answer.
- Answer attempts are saved to the signed-in student's account and the completed set has an answer-review screen.
- The database enforces two free set starts per subject. Active approved Premium access is checked against the student's authenticated email and the premium access expiry.
- The question-delivery, answer-submission and answer-review RPCs require authentication. Direct access to the answer-bearing legacy retrieval function is restricted to the service role.

### Current content limitation

The 57 currently available sets are School Practice sets: 19 subjects × 3 difficulty levels × 80 questions = 4,560 original practice questions. They are not represented as official WAEC/JAMB past questions. The database currently has no source-verified year-specific WAEC/JAMB question sets, so those options will appear only when properly sourced and verified content is added.

The Past Questions page has been added to the GitHub source. It still needs end-to-end testing with a confirmed student account, a second account that reaches the free-set limit, and an active Premium account. GitHub source changes do not by themselves prove that the Netlify deployment has updated.

 
### Latest Past Questions hardening

- A question attempt is now linked to its owning question-set session.
- A unique database index prevents a second answer from being recorded for the same question in the same session.
- Answer review returns only attempts linked to the signed-in user's own session.
- Unauthenticated calls to session start, answer submission and answer review were checked and rejected by the authentication guard.
- The Past Questions JavaScript passed another syntax check after these changes.
- Added `sitemap.xml` entries for the home page and Past Questions page, plus `robots.txt` pointing crawlers to the sitemap.

 
### Premium access and payment-linking correction

- The main quiz page no longer trusts a browser-only `ba_access` local-storage value to unlock Premium.
- It checks the signed-in student's own approved `premium_access` row and verifies that the access window is currently active.
- The home page directs students to the shared sign-in/sign-up page before they submit payment.
- Payment approval now requires a confirmed Supabase account matching the payment email.
- Premium approval links access to the confirmed account found by email, rather than trusting a user ID supplied in a payment submission.
- Premium access duration is 30 days, matching the database approval function and email notification.
- Five existing approved Premium records were safely linked to matching confirmed accounts. None of those five records is currently within its active date window.
- JavaScript syntax checks passed for both `app.js` and `past-questions.html`.

### Deployment status

The source has been updated on GitHub. The live Netlify URLs could not be opened by the available checker, so deployment and browser behaviour still require a real-device check after Netlify finishes publishing the latest commit.

 
### Past Questions resume and access hardening

- An unfinished Past Questions set is now saved locally with its session identifier and selected filters, tied to the signed-in user's Supabase ID.
- On return, the page calls the same session-bound start RPC, which returns the already-created set instead of consuming another free attempt.
- Previously saved answers are reloaded from the authenticated review RPC so the student resumes at the first unanswered question.
- Logging out clears the local resume pointer; finishing a set clears it after the saved review loads.
- The Past Questions catalog RPC is now executable by authenticated users only. The set-start, answer-submit and answer-review RPCs are also blocked to anonymous users.
- Service worker cache advanced to `brain-arena-v5` so clients fetch the latest JavaScript and Past Questions page.

### Official question sourcing gate

The current database contains 4,560 published **School Practice / Original practice** questions across 57 complete sets. It contains no source-verified WAEC, JAMB or NECO question sets. Official sets must not be published unless the exam board/source, year, URL and content permission are confirmed. The database enforces source metadata and a year for verified exam-board questions; each published set must contain exactly 80 distinct questions for the current Brain Arena delivery format.

 
### Official past-question import workflow (database ready)

The database now has an admin-only source and rights-clearance register:

- `past_question_import_batches` stores exam board, year, subject, difficulty, source identity and URL, permission basis, permission evidence, rights confirmation, and review state.
- `past_question_import_items` stores the 80 numbered multiple-choice questions and their answer explanations for a batch.
- Both tables have RLS enabled and only admin-role accounts can access them.
- `approve_past_question_import_batch(uuid)` requires an admin, explicit rights confirmation, and exactly 80 distinct complete questions.
- `publish_past_question_import_batch(uuid)` requires an approved, rights-cleared batch and publishes exactly 80 questions with verified source metadata. It refuses to overwrite an existing published set for the same board, year, subject and difficulty.
- Both publishing functions are unavailable to anonymous users and require an authenticated admin role at execution time.

This is a database workflow, not a claim that any official question content has been obtained or licensed. The import register currently starts empty. Do not mark a batch rights-cleared unless the actual source and permission basis have been checked.

 
### Exam-board source research notes (22 December 2026)

- **WAEC:** Its official Nigeria portal links to WAEC e-Learning for subject study guides and past-exam insights: https://www.waeconline.org.ng/e-learning . WAEC Nigeria's FAQ also directs candidates to its e-learning platform for practice questions: http://e-learning.waecnigeria.com . These are authoritative places to study and verify exam context, but public availability alone is not a licence to copy and republish the question text in Brain Arena.
- **JAMB:** The official JAMB website and e-Facility are authoritative for exam and candidate information. JAMB has also published a warning that purported "digital questions" claiming to cover past CBT questions can be fake. Do not import third-party question dumps as verified JAMB questions without independent provenance and rights clearance. Reference: https://www.jamb.gov.ng/Speeches-Presentation/POLICY_2021.pdf
- **NECO:** The official starting point for notices and downloadable examination resources is https://neco.gov.ng/ . The reviewed official page did not establish an openly licensed past-question archive. Treat third-party NECO papers as unverified until provenance and permission are checked.
- **Import decision:** No new official question rows were imported as a result of this research. The verified official-question count remains zero. The intake register must be completed with a real source, exact year, subject, rights basis and evidence before an administrator can approve and publish a batch.

The WAEC, JAMB and NECO references above are research starting points, not permission grants. Source authenticity and permission to reproduce are separate checks.

 
### Admin import page

- Added `admin-past-question-import.html` and linked it from the signed-in admin dashboard.
- The page requires Supabase sign-in and an admin role before showing the import workspace.
- It validates the 80-row JSON payload in the browser, creates a source/rights batch, inserts the question records, then calls the database approval and publication functions.
- The database independently repeats the critical checks; browser-side validation is not treated as a security boundary.
- Service worker cache is now `brain-arena-v6` and includes the import page.
- The page's inline JavaScript passed a syntax check. It has not yet been tested with a real administrator account or a rights-cleared sample batch.

### Past Questions sourcing and rights controls

- The current catalogue contains 57 School Practice sets: 19 subjects across Foundation, Intermediate and Advanced, with 80 distinct questions in each set (4,560 published questions).
- School Practice questions are original Brain Arena practice material and must not be represented as official WAEC, NECO or JAMB past questions.
- The `past_questions` table records `rights_status`, `rights_holder`, `rights_evidence_url` and `rights_reviewed_at`.
- Published official-board question text is blocked unless its source is verified and a documented public-domain, licensed or permission-granted reproduction basis is recorded. A link-only reference is not permission to reproduce question text.
- Do not import copyrighted exam questions merely because they are publicly viewable online. Use official links, licensed material, public-domain content, or written permission where required.

### Official Past Questions import review

- Import batches and their 80 question items are stored in `past_question_import_batches` and `past_question_import_items`; RLS limits table management to authenticated administrators.
- Approval requires exactly 80 distinct questions, an admin reviewer, and explicit rights clearance.
- A source URL or public release alone is not treated as permission to reproduce official exam text. Publication is limited to a documented public-domain, open-license, or written-permission basis with evidence URL.
- Publishing writes the rights status, rights holder, evidence URL and review timestamp into each `past_questions` row. The database constraint prevents an official set from being published without these fields.
- Approval and publication RPCs are executable by authenticated users only and independently verify the caller's admin role.
- The import workflow is currently database-backed. A dedicated admin screen and real signed-in administrator end-to-end test remain outstanding.

### Admin import form alignment

- The admin import page now offers only written permission, an open licence, or verified public-domain material as publishable rights bases.
- Every official import requires a separate rights-evidence URL and an explicit rights-holder/licensor name.
- The import form describes each 80-question batch as a Brain Arena study set, not automatically as a complete official exam paper.
- The service-worker cache was advanced to v7 so browsers can fetch the updated import page.
- The project currently has one administrator account. The existing workflow performs the approval and publication actions after the admin confirms the evidence; a second-person independent review workflow has not yet been implemented.

### Connect: direct messages and reading groups

- The Connect upgrade is recorded in `connect-upgrade.sql` and has been applied to the linked Supabase project.
- New conversations are restricted to `direct` and `group`; the legacy eight subject-room records were converted to groups while preserving their messages and memberships.
- `connect.html` provides confirmed-account sign-in, direct messages, reading-group creation, group member invitations, message read receipts, profile display-name editing, and a points leaderboard without rank badges.
- Display names are saved in `connect_profiles` and copied to existing Brain Arena leaderboard records. The directory prioritises the saved Connect profile name.
- Direct-message creation checks verified account status, active restrictions and mutual blocks. Group member invitations are restricted to group owners/admins.
- The frontend is connected to Supabase using the public publishable key only; no service-role key is exposed.
- A real multi-account browser test is still required for sending, reading, group invitations, and realtime updates.
