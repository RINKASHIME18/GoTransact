-- ============================================================
-- GeoTransact: Philippine ID Verification System
-- Run this script in your Supabase SQL Editor.
-- ============================================================
-- This adds a full "Verify your Philippine ID" flow:
--   1. Users submit their government ID (type, number, photo).
--   2. Admins approve/reject the request in the Admin Dashboard.
--   3. On approval, users.is_id_verified = TRUE and the verified
--      badge appears next to their name across the app.
-- ============================================================

-- 1. Verification requests table
CREATE TABLE IF NOT EXISTS public.verification_requests (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    id_type           TEXT NOT NULL,   -- e.g. 'National ID (PhilSys)'
    full_name_on_id   TEXT,
    id_number         TEXT,
    id_front_url      TEXT NOT NULL,   -- public URL of the uploaded ID photo
    selfie_url        TEXT,            -- optional selfie for face matching
    status            TEXT NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'approved', 'rejected')),
    rejection_reason  TEXT,
    reviewed_by       UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    reviewed_at       TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_verification_requests_user   ON public.verification_requests (user_id);
CREATE INDEX IF NOT EXISTS idx_verification_requests_status ON public.verification_requests (status);

-- 2. Make sure the users table carries the verified flags
ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS is_id_verified    BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS is_phone_verified BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS is_f2f_verified   BOOLEAN DEFAULT false;

-- 3. Row Level Security (RLS)
ALTER TABLE public.verification_requests ENABLE ROW LEVEL SECURITY;

-- Users can read their own requests
CREATE POLICY "Users can view own verification requests"
    ON public.verification_requests FOR SELECT
    USING (auth.uid() = user_id);

-- Users can submit a request (status always starts as 'pending')
CREATE POLICY "Users can submit verification requests"
    ON public.verification_requests FOR INSERT
    WITH CHECK (auth.uid() = user_id AND status = 'pending');

-- Users can edit their own request only while it is still pending
CREATE POLICY "Users can update own pending verification request"
    ON public.verification_requests FOR UPDATE
    USING (auth.uid() = user_id AND status = 'pending')
    WITH CHECK (auth.uid() = user_id AND status = 'pending');

-- 4. Admin helper (also defined in fix_users_recursion.sql; safe to re-run)
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN AS $$
BEGIN
  RETURN (
    SELECT role = 'admin'
    FROM public.users
    WHERE id = auth.uid()
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Admins can read all requests (is_admin() is SECURITY DEFINER, avoids RLS recursion)
CREATE POLICY "Admins can view all verification requests"
    ON public.verification_requests FOR SELECT
    USING (public.is_admin());

-- 5. Admin review RPC — approves/rejects and flips the verified flag atomically
CREATE OR REPLACE FUNCTION public.admin_review_verification(
    p_request_id uuid,
    p_approve    boolean,
    p_reason     text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id uuid;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Only admins can review verifications';
    END IF;

    SELECT user_id INTO v_user_id
    FROM public.verification_requests
    WHERE id = p_request_id;

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Verification request not found';
    END IF;

    UPDATE public.verification_requests
    SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        rejection_reason = CASE WHEN p_approve THEN NULL ELSE COALESCE(p_reason, 'Not provided') END,
        reviewed_by = auth.uid(),
        reviewed_at = NOW(),
        updated_at = NOW()
    WHERE id = p_request_id;

    -- Flip the public verified flag so badges appear immediately
    UPDATE public.users
    SET is_id_verified = p_approve
    WHERE id = v_user_id;
END;
$$;

-- 6. Realtime (safe-guarded so it can be re-run)
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
    ) AND NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND tablename = 'verification_requests'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.verification_requests;
    END IF;
END;
$$;

-- ============================================================
-- IMPORTANT — Storage bucket setup (do this in the dashboard):
--   Storage → New bucket → name: id_verifications → Public bucket.
-- Public bucket = the admin panel can open the ID image by URL directly.
-- For production you should use a PRIVATE bucket and generate signed URLs
-- for the admin instead, since ID photos are sensitive personal data.
-- ============================================================
