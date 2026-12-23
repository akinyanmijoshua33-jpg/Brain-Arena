# Brain Arena

**LEARN · PRACTISE · GROW — YOUR NEXT LEVEL STARTS HERE.**

Brain Arena is a student learning platform with an Academic Centre, exam practice, and a Connect community.

Live site: https://unrivaled-marshmallow-303273.netlify.app/

## Main areas

- **Academic Centre** — SS1–SS3 learning content across 19 subjects and three school terms, with topic-based learning and practice.
- **Exam Practice** — 80-question School Practice sets. Students choose a subject and difficulty (Foundation, Intermediate, or Advanced).
- **Connect** — direct messages, reading groups, profile names, and leaderboard features.
- **Admin** — administrative pages for payment review and question-import workflows.

## Past Questions: what is currently available

The current catalogue contains **57 School Practice sets**: 19 subjects × 3 difficulty levels × 80 questions = **4,560 original practice questions**.

These are Brain Arena School Practice questions. They are **not official WAEC, JAMB, or NECO past questions**. The verified official-question count is currently zero. Official exam-board content must not be described as verified or published unless its source and the right to reproduce it have both been checked and documented.

The Past Questions flow supports authenticated set starts, saved answer attempts, explicit final submission, scoring, and answer review. A completed set is scored from the number of correct answers out of 80. Static code and database checks do not replace real-device end-to-end testing with student and administrator accounts.

## Student payment submission

The home page includes a manual OPay payment-submission form. A student transfers the displayed amount, then submits their name, the email address of their confirmed Brain Arena account, transaction reference, payment date/time, and receipt. The form uploads the receipt to the private `payment-receipts` bucket under `public-submissions/`, then inserts a pending row into `payment_submissions`. Submitting a receipt does not approve Premium access; an administrator must review it.

The live Supabase project has an INSERT-only RLS policy for this public submission path. It permits anonymous or authenticated visitors to create only pending submissions with no user ID, no review identity, and no Premium start/expiry timestamps. The receipt bucket is private, accepts JPG, PNG, WebP, and PDF files up to 5 MB, and has a separate admin-only read policy. The deployed `admin_review` Edge Function is active and JWT verification is enabled.

The browser form limits receipt selection to those supported file types and checks the MIME type and 5 MB limit before upload. A rolled-back database test confirmed that the `anon` role can insert a pending payment submission under the policy without leaving a test row behind. This does not replace a real receipt upload and administrator approval test on a real device.

## Supabase configuration

The site uses the project's public Supabase publishable key in the browser. **Never put a Supabase service-role or secret key in client-side files.**

The public site configuration is already present in the current source. Do not replace it with placeholder text. Database migrations and SQL scripts in this repository should be reviewed and applied in the intended order; do not rerun setup scripts blindly against a live database.

Server-side functions, secrets, email delivery, and payment processing must be checked in the linked Supabase project. Do not assume that a function or secret is deployed merely because a README mentions it.

## Deployment

1. Download or clone the repository's intended deployment version.
2. Confirm that `index.html` is at the publish directory root.
3. Deploy the site files to the configured static host.
4. After publishing, test the live site on a real device: sign up, confirm an account, sign in, open each navigation area, and verify the relevant authenticated actions.
5. Test administrator-only workflows with an authorized admin account. Never use a real payment as a test.

A successful syntax check, ZIP integrity check, or GitHub Actions run verifies only the checks it actually performed. It does not certify the live website, authentication, payment approval, Connect uploads, or all database workflows.

## Current verification boundary

The source includes the Academic Centre, Exam Practice, Connect, and admin pages. The Past Questions package has received static syntax and structure checks, and its database submission/scoring functions have been reviewed. However, a complete real-account, multi-user, end-to-end browser test and confirmation of the latest Netlify deployment are still required before calling the whole product production-ready.

## Security and content notes

- Keep secret/service-role credentials server-side only.
- Review Supabase security-advisor findings and RLS policies before changing access controls.
- Do not publish third-party exam questions without documented reproduction rights.
- Use test accounts and non-payment test data for verification.
