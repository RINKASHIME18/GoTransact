-- This script fixes the "infinite recursion" error on the users table.
-- The error happens because a policy on 'users' is trying to query 'users' itself.
-- We fix this by using a 'SECURITY DEFINER' function to check the role, 
-- which bypasses RLS for that specific check and breaks the loop.

-- 1. Create a helper function to check admin status securely
CREATE OR REPLACE FUNCTION is_admin()
RETURNS BOOLEAN AS $$
BEGIN
  RETURN (
    SELECT role = 'admin'
    FROM public.users
    WHERE id = auth.uid()
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Drop the old recursive policies (you might need to adjust names if you named them differently)
-- These are common names for policies that cause this issue:
DROP POLICY IF EXISTS "Admins can view all users" ON users;
DROP POLICY IF EXISTS "Admins can update any user" ON users;
DROP POLICY IF EXISTS "Users can view all users" ON users;

-- 3. Create new, non-recursive policies
-- Allow users to see their own profile
CREATE POLICY "Users can view own profile" 
ON users 
FOR SELECT 
USING (auth.uid() = id);

-- Allow admins to see all users (using the function to break recursion)
CREATE POLICY "Admins can view all profiles" 
ON users 
FOR SELECT 
USING (is_admin());

-- Allow admins to update users
CREATE POLICY "Admins can update profiles" 
ON users 
FOR UPDATE 
USING (is_admin());
