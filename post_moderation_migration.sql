-- ============================================================
-- GeoTransact: Post-Approval Moderation System Migration
-- Run this script in your Supabase SQL Editor.
-- ============================================================

-- ── 1. SCHEMA CHANGES: Add Moderation Fields to Posts Table ──

-- Add approval_status text column with check constraint
ALTER TABLE public.posts
  ADD COLUMN IF NOT EXISTS approval_status TEXT DEFAULT 'pending' NOT NULL,
  ADD CONSTRAINT check_approval_status CHECK (approval_status IN ('pending', 'approved', 'rejected'));

-- Add audit columns to track which admin moderated the post
ALTER TABLE public.posts
  ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

-- Backfill existing active posts to 'approved' so they remain visible to the public
UPDATE public.posts 
SET approval_status = 'approved' 
WHERE status = 'active' OR status = 'completed' OR is_completed = true;


-- ── 2. ROW LEVEL SECURITY (RLS) POLICIES ON POSTS ──

-- Ensure RLS is enabled on the posts table
ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;

-- Drop old select and insert policies if they exist (to avoid duplicates or conflicts)
DROP POLICY IF EXISTS "Enable read access for all users" ON public.posts;
DROP POLICY IF EXISTS "Allow public read access" ON public.posts;
DROP POLICY IF EXISTS "Allow read for everyone" ON public.posts;
DROP POLICY IF EXISTS "Anyone can select posts" ON public.posts;
DROP POLICY IF EXISTS "Public can select approved posts" ON public.posts;
DROP POLICY IF EXISTS "Creators can select own posts" ON public.posts;
DROP POLICY IF EXISTS "Admins can select all posts" ON public.posts;
DROP POLICY IF EXISTS "Creators can insert own posts" ON public.posts;
DROP POLICY IF EXISTS "Admins can update any post" ON public.posts;
DROP POLICY IF EXISTS "Admins can delete any post" ON public.posts;

-- Policy 1: Public/General Users - Can ONLY SELECT approved posts
CREATE POLICY "Public can select approved posts"
ON public.posts
FOR SELECT
USING (approval_status = 'approved');

-- Policy 2: Post Creators (Authenticated) - Can SELECT their own posts of any status (history view)
CREATE POLICY "Creators can select own posts"
ON public.posts
FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

-- Policy 3: Post Creators (Authenticated) - Can INSERT a post
CREATE POLICY "Creators can insert own posts"
ON public.posts
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id);

-- Policy 4: Admins - Can SELECT all posts regardless of status
CREATE POLICY "Admins can select all posts"
ON public.posts
FOR SELECT
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.users
    WHERE users.id = auth.uid() AND users.role = 'admin'
  )
);

-- Policy 5: Admins - Can UPDATE all posts (approve/reject/delete)
CREATE POLICY "Admins can update any post"
ON public.posts
FOR UPDATE
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.users
    WHERE users.id = auth.uid() AND users.role = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.users
    WHERE users.id = auth.uid() AND users.role = 'admin'
  )
);

-- Policy 6: Admins - Can DELETE all posts
CREATE POLICY "Admins can delete any post"
ON public.posts
FOR DELETE
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.users
    WHERE users.id = auth.uid() AND users.role = 'admin'
  )
);


-- ── 3. ADMIN NOTIFICATION: Database Trigger ──

-- Create the function to automatically notify all admins on new pending post insertions
CREATE OR REPLACE FUNCTION notify_admins_of_pending_post()
RETURNS TRIGGER AS $$
DECLARE
  admin_record RECORD;
BEGIN
  IF NEW.approval_status = 'pending' THEN
    FOR admin_record IN 
      SELECT id FROM public.users WHERE role = 'admin'
    LOOP
      INSERT INTO public.notifications (user_id, title, content, type, is_read, created_at)
      VALUES (
        admin_record.id,
        'Pending Post Approval',
        'A new post "' || NEW.content || '" requires your moderator review.',
        'moderation',
        false,
        NOW()
      );
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Bind the function as a trigger on the posts table
DROP TRIGGER IF EXISTS trigger_notify_admins_of_pending_post ON public.posts;
CREATE TRIGGER trigger_notify_admins_of_pending_post
  AFTER INSERT ON public.posts
  FOR EACH ROW
  EXECUTE FUNCTION notify_admins_of_pending_post();


-- ── 4. REALTIME ENABLEMENT ──

-- COMMENTED OUT: The posts table is already a member of the supabase_realtime publication!
-- ALTER PUBLICATION supabase_realtime ADD TABLE public.posts;
