# Teenigram (Flutter + Supabase)

Email-code (OTP) sign-up and login, Google login, "Your Info" onboarding, Chats / Contacts / Settings tabs,
stories (24h), chat folders, Saved Messages, pinned and muted chats, online status, unread badges,
read ticks, 1:1 chats, groups, channels, photos, replies, edits, deletes and emoji reactions.

## A. Supabase setup (works from a phone browser)
1. SQL Editor -> New query -> paste ALL of supabase/schema.sql -> Run. Safe to run again after updates.
   It only creates objects starting with tg_, so it never touches other tables in your project.
2. Authentication -> URL Configuration -> add redirect URL: io.teenigram.app://login-callback/
3. **Make the email show a code** (required for the OTP screen):
   Authentication -> Email Templates. Edit BOTH "Confirm sign up" and "Magic Link" so the body contains
   the code, for example:

       <h2>Your Teenigram code</h2>
       <p>Enter this code in the app: <b>{{ .Token }}</b></p>

   (If the email only has a link, the app has nothing to type in.)
4. Email limits: Supabase's built-in sender only allows a few emails per hour, which is fine for a first test
   but not for real users. Before sharing the app, set your own sender under Authentication -> SMTP Settings
   (Resend, Brevo, Gmail SMTP, etc.).
5. Google login (optional): Google Cloud Console -> Credentials -> OAuth client ID (Web). Authorized redirect URI:
   https://astqkrhebkiihrtpvqle.supabase.co/auth/v1/callback
   Then Supabase -> Authentication -> Providers -> Google -> enable and paste Client ID + Secret.

## B. Get the app on your phone

### Option 1: no computer (GitHub builds the Android APK)
1. New GitHub repository -> upload everything in this folder (including the hidden .github folder).
2. Actions -> "Build Teenigram APK" -> Run workflow (about 8 minutes).
3. Open the finished run -> Artifacts -> teenigram-apk -> download, unzip, install app-release.apk.

### Option 2: on a computer
    flutter create --org io.teenigram --project-name teenigram .
    python3 tool/patch_android.py
    flutter pub get
    flutter run

iPhone builds need a Mac. Add to ios/Runner/Info.plist:
    <key>NSPhotoLibraryUsageDescription</key><string>Send photos in chats</string>
    <key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key>
    <array><string>io.teenigram.app</string></array></dict></array>

## Not included
Voice/video calls, live streams, bots, wallet/payments, push notifications, "Devices" list.
Never put your Supabase secret / service_role key in the app. The publishable key in lib/config.dart is safe.

## Teenigram feature additions (v0.2.0)
- Purple/dark mobile theme and five-section navigation: Chats, Contacts, Explore, Calls and Settings.
- Explore feed with text/photo posts, topic filters, public channel discovery, reactions and post reporting.
- In-app notification inbox and per-category notification preferences.
- Shared photo gallery sourced from chat media.
- Safety actions in direct chats: report and block; blocked users cannot start a new direct conversation.
- Supabase schema additions for posts, reactions, reports, notifications, call history, notification preferences and blocks.

## Apply the updated database schema
If this is an existing Teenigram Supabase project, open Supabase SQL Editor and run the updated complete `supabase/schema.sql`. The script uses `tg_`-prefixed objects and `IF NOT EXISTS` / replaceable policies for repeatable setup. Review the SQL before applying it to any production database and take a backup first.

## Current limitations
- The Calls screen and call-history table are present, but live audio/video calling is not implemented. A real WebRTC/calling provider and signaling implementation are required before calls can be enabled.
- Notification preferences and in-app notification records are implemented. Remote Android push delivery requires Firebase Cloud Messaging configuration and a trusted server-side sender.
- Media Gallery currently displays shared chat photos. Video, file and link galleries need their own typed attachment metadata before they can be accurately listed.
- Explore currently supports text/photo posts, topic filtering, reactions and reporting. A full comments system, ranking algorithm and moderation console are not included in this build.
