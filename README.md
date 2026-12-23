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
