-- ============================================================
-- GeoTransact: User Reporting System — Supabase Schema
-- Run this in your Supabase SQL Editor
-- ============================================================

-- 1. Create the user_reports table
CREATE TABLE IF NOT EXISTS user_reports (
  report_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id       UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  reported_user_id  UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  reason_category   TEXT NOT NULL, -- e.g., 'Scam', 'Harassment', 'No-show', 'Illegal Items'
  description       TEXT,
  status            TEXT DEFAULT 'Pending' CHECK (status IN ('Pending', 'Reviewed', 'Resolved')),
  created_at        TIMESTAMPTZ DEFAULT NOW()
);

-- 2. RLS: Only reporters can see their own reports, Admins can see all
ALTER TABLE user_reports ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can create reports"
  ON user_reports FOR INSERT
  WITH CHECK (auth.uid() = reporter_id);

CREATE POLICY "Users can view their own sent reports"
  ON user_reports FOR SELECT
  USING (auth.uid() = reporter_id);

-- Admin Policy (Assumes an 'is_admin' boolean column in your users table)
CREATE POLICY "Admins can view all reports"
  ON user_reports FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM users
      WHERE users.id = auth.uid() AND users.role = 'admin'
    )
  );

-- 3. Enable Realtime
ALTER PUBLICATION supabase_realtime ADD TABLE user_reports;
