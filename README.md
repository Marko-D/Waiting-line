# Waiting Line

A white-label "take a number" queue for clinics, barbers and any walk-in business.

- **Take a number**: customers get a ticket on their phone or a tablet at the door and see how many people are ahead and the estimated wait.
- **Now serving**: a big-screen board for the waiting room. It flashes, plays a sound and reads the number out loud on each call.
- **Staff**: call next, call again, mark done or no-show, and clear the line.
- **Settings**: your brand (name, logo, colour, ticket prefix, chair/room wording, announcement text and language), plus per-device sound and voice. Hidden in full screen.

Customers never sign in. Staff sign in with email and password.

## What's in the repo

| Path | What it is |
| --- | --- |
| `index.html` | The app (static page, Supabase in the browser) |
| `api/config.js` | Vercel function that gives the page its Supabase URL and public key |
| `supabase/schema.sql` | Tables, access rules and functions; run once in Supabase |
| `vercel.json` | Vercel settings |
| `artifact/waiting-line.html` | The original Claude artifact version (uses Claude's built-in storage) |

## Set up (about 10 minutes)

### 1. Supabase
1. Create a free project at [supabase.com](https://supabase.com).
2. Open **SQL Editor → New query**, paste all of `supabase/schema.sql` and press **Run**.
3. Add your staff. In the SQL editor run, once per person:
   ```sql
   insert into public.staff (email) values ('you@your-business.com');
   ```
4. Create the same people as users: **Authentication → Users → Add user → Create new user**, with email and password, and tick **Auto Confirm User**.
5. Recommended: **Authentication → Sign In / Providers → Email** → turn off **Allow new users to sign up**, so only people you add can log in.
6. Copy the **Project URL** and the **anon / publishable key** from **Project Settings → API**.

### 2. Vercel
1. On [vercel.com/new](https://vercel.com/new), import this GitHub repository. Framework preset: **Other**. No build command.
2. Under **Environment Variables**, add:
   - `SUPABASE_URL`: the Project URL
   - `SUPABASE_ANON_KEY`: the anon / publishable key
3. Press **Deploy**. Every push to `main` redeploys automatically.

(Adding Supabase through the Vercel Marketplace integration also works: it sets these variables for you.)

### 3. First run
Open your Vercel URL, press **Staff sign in** at the bottom, sign in, then open **Settings** to set your name, logo, colour and announcement.

Suggested devices:
- **Door tablet** on *Take a number*, in full screen.
- **TV** on *Now serving*, in full screen. Tap **Tap to turn on sound** once so it can play sound and speak.
- **Staff phones** on *Staff*.

## How it works

- Tickets hold no personal data and are readable by anyone with the link. Customer names live in a staff-only table.
- Customers can only take a number or leave the line with their own ticket's secret token. Calling, changing and clearing tickets and saving settings are limited to emails in `public.staff`.
- Numbering is atomic in the database, so two people never get the same number, and two staff never call the same ticket.
- Screens update live through Supabase Realtime, with a refresh every 15 seconds as a backup.
- Voice announcements use the device's built-in speech voices. Pick the voice and language in Settings.
