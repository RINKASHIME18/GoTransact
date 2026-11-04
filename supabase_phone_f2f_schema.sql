-- ============================================================
-- GeoTransact: Phone + Face-to-Face Trust Features
-- Run this script in your Supabase SQL Editor.
-- ============================================================
--   1. Adds a `phone` column so users can link their mobile number.
--   2. Adds `is_phone_verified` and `is_f2f_verified` flags
--      (they may already exist from setup_profile_features.sql).
--   3. Adds `karma_points` (shown in the app as "Geo Points").
--   4. Allows users to update their own profile row so linking a
--      phone number / confirming a meetup actually saves.
-- ============================================================

ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS phone             TEXT,
    ADD COLUMN IF NOT EXISTS is_phone_verified BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS is_f2f_verified   BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS karma_points      INTEGER DEFAULT 0;

-- Users must be able to update their own row (link phone, confirm F2F, etc.)
-- We drop + recreate to keep this script safe to re-run.
DROP POLICY IF EXISTS "Users can update own profile" ON public.users;

CREATE POLICY "Users can update own profile"
    ON public.users FOR UPDATE
    USING (auth.uid() = id)
    WITH CHECK (auth.uid() = id);
