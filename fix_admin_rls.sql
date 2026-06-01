-- This script adds Row-Level Security (RLS) policies to allow admins to modify and delete posts.
-- Run this in your Supabase SQL Editor.

-- Ensure RLS is enabled on the posts table
ALTER TABLE posts ENABLE ROW LEVEL SECURITY;

-- 1. Allow admins to UPDATE any post (e.g., changing status to 'deleted', approving, etc.)
CREATE POLICY "Admins can update any post" 
ON posts 
FOR UPDATE 
USING (
  (SELECT role FROM users WHERE id = auth.uid()) = 'admin'
);

-- 2. Allow admins to DELETE any post (e.g., 'Delete Forever' functionality)
CREATE POLICY "Admins can delete any post" 
ON posts 
FOR DELETE 
USING (
  (SELECT role FROM users WHERE id = auth.uid()) = 'admin'
);
