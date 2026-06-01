-- Table to store blocked users
CREATE TABLE IF NOT EXISTS public.blocked_users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    blocker_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    blocked_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    
    -- Prevent duplicate blocks
    UNIQUE(blocker_id, blocked_user_id),
    
    -- Prevent blocking yourself
    CONSTRAINT cannot_block_self CHECK (blocker_id <> blocked_user_id)
);

-- Enable RLS
ALTER TABLE public.blocked_users ENABLE ROW LEVEL SECURITY;

-- Policy: Users can view their own blocks
CREATE POLICY "Users can view their own blocked list"
ON public.blocked_users
FOR SELECT
TO authenticated
USING (auth.uid() = blocker_id);

-- Policy: Users can block others
CREATE POLICY "Users can block others"
ON public.blocked_users
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = blocker_id);

-- Policy: Users can unblock others
CREATE POLICY "Users can unblock users"
ON public.blocked_users
FOR DELETE
TO authenticated
USING (auth.uid() = blocker_id);

-- Add helper columns to users table for settings if they don't exist
ALTER TABLE public.users 
ADD COLUMN IF NOT EXISTS geofence_radius FLOAT DEFAULT 5.0,
ADD COLUMN IF NOT EXISTS notification_sensitivity TEXT DEFAULT 'Medium';
