# ManaLekka

Digital ledger (Khatabook-style) for Indian shops and individuals to track money given (**You gave** — red, debit) and received (**You got** — green, credit).

- **Balance formula:** `Balance = gave - got`
  - Positive (`Dr`): the other person will give you money.
  - Negative (`Cr`): you must pay them.
- **Stack:** Single `index.html` (HTML, CSS, plain JS), `config.js`, `logo.jpg`, `logo.jpg`, `netlify.toml`, and `setup.sql`. **Zero build step.**

---

## 1. Try It Locally (No-Key Mode)
Open `index.html` directly in a browser (or serve this folder locally).  
When `config.js` has empty `url` and `key`, accounts and data stay in that browser's `localStorage` with sample customers. Password reset and desktop PDF share links require Supabase.

---

## 2. Connect a Brand-New Supabase Project (Live Multi-Device Sync)
> **Important:** Run `setup.sql` in a **brand-new** Supabase project. Do **not** mix it with the legacy Next.js migrations (`001`–`004`).

1. Create a free project at [supabase.com](https://supabase.com).
2. Open **SQL Editor**, paste the entire contents of `setup.sql`, and click **Run**.  
   This creates:
   - `public.profiles` (with `reminder_template` synced across devices)
   - `public.parties` (with name/category constraints and `unique (id, user_id)`)
   - `public.transactions` (with cascade delete and `amount > 0`, `mode` checks)
   - Row Level Security (`own_rows`) on all three tables
   - `supabase_realtime` publication for live laptop + phone sync
   - `public.email_registered(text)` RPC for login error UX
   - Private `ledger-reports` storage bucket (5 MB, PDF only) for 7-day signed share links
3. Go to **Project Settings → API Keys** and copy your **Project URL** and **publishable (`anon`) key**.
4. Paste both into `config.js`. **Never** put a `service_role` or secret key in client files.

---

## 3. Deploy to Netlify (Zero Build Step)
### Option A: Drag & Drop
1. Go to [app.netlify.com/drop](https://app.netlify.com/drop) and drag this folder (`index.html`, `config.js`, `logo.jpg`, `logo.jpg`, `netlify.toml`) onto the page.
2. Claim the site with a free Netlify account.

### Option B: Private GitHub Repository
1. Push this folder to a private GitHub repo.
2. In Netlify: **Add new site → Import an existing project** → select the repo.
3. Build command: *(leave empty)* · Publish directory: `.` (already set in `netlify.toml`).
4. Deploy.

### Required Supabase Auth URL Setup
In **Supabase → Authentication → URL Configuration**:
- Set **Site URL** to your Netlify address (e.g. `https://your-site.netlify.app`).
- Add that same address to **Redirect URLs** (plus `http://localhost` if testing locally).

### Add to Phone Home Screen
Open your Netlify URL on your phone → browser menu → **Add to Home screen**.

---

## 4. Production Security & Email Checklist
- **Custom SMTP (required for real users):** Supabase's built-in email only sends to project team members. Configure a custom SMTP provider (e.g. Resend, Brevo, AWS SES) in **Authentication → Emails / SMTP Settings** so password resets and sign-up confirmations reach any email.
- **Email Confirmation:** If temporarily disabled during initial testing, **re-enable "Confirm email"** once custom SMTP is working.
- **`email_registered()` caveat:** This RPC lets the login screen distinguish an unregistered email (`"Please create an account first."`) from a wrong password (`"Invalid email or password."`). Because it reveals whether an email exists, consider adding rate limiting or removing it before a large public launch.
- **Forgot-password rate limits & backups:** Monitor Supabase Auth rate limits and enable periodic database backups in your Supabase dashboard.
- **Desktop PDF Share Links:** Uploaded to the private `ledger-reports` bucket with 7-day signed URLs (`<user_id>/<party_id>/report.pdf`). Deleting a party triggers best-effort cleanup of its stored report.

---

## 5. Files in This Folder
| File | Purpose |
|---|---|
| `index.html` | Complete ManaLekka app (UI, auth, live sync, reminders, PDF with embedded TTF fonts) |
| `config.js` | Supabase Project URL and publishable (`anon`) key |
| `setup.sql` | Single unified, idempotent Supabase schema + RLS + Realtime + `ledger-reports` bucket |
| `logo.jpg` | Browser tab favicon |
| `logo.jpg` | Brand logo used throughout the app and PDF statements |
| `netlify.toml` | Zero-build publish config and security/cache headers |
| `README.md` | Setup, deployment, and security notes |
