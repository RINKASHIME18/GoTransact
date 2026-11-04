# GeoTransact

GeoTransact is a Flutter app that uses Supabase for authentication and data.

## Deploy the Flutter web app to Vercel

The repository root is the Flutter project. It includes a Vercel build script
that installs Flutter 3.41.2 when needed, builds the web app, and serves the
Flutter entry point for client-side routes.

1. Import this repository in Vercel and keep the project root at the repository
   root.
2. Deploy using the checked-in `vercel.json` settings. The build output is
   `build/web`.
3. In **Project Settings → Environment Variables**, set `SUPABASE_URL` to the
   Supabase project URL and `SUPABASE_ANON_KEY` to its public anon key. Enable
   both for Production and Preview, then redeploy. Do not use the service-role
   key.
4. Copy the production URL assigned by Vercel.

## Enable Google sign-in

Google sign-in is handled by Supabase. After you have the Vercel production URL:

1. In Supabase, open **Authentication → URL Configuration**. Set the **Site
   URL** to the production URL and add `https://<production-host>/**` to the
   **Redirect URLs** allow list. For Vercel preview deployments, add
   `https://*.vercel.app/**` as well. The Site URL/redirect target should be the
   Vercel app, not the Supabase `/auth/v1/callback` endpoint.
2. In **Authentication → Providers → Google**, enable Google and enter the
   OAuth client ID and client secret from Google Cloud Console.
3. In Google Cloud Console, add this authorized redirect URI to the Google
   OAuth web client:
   `https://sacszfthnvhzueflvtsz.supabase.co/auth/v1/callback`
4. Save the settings and test sign-in on the production URL.

The Flutter app uses the Supabase project URL and public anon key. Do not put a
Supabase service-role key in the app or Vercel environment variables.

## Build locally

```powershell
flutter pub get
flutter build web --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your-public-anon-key
```

The generated site is in `build/web`.
