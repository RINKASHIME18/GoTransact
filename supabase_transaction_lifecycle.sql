-- ============================================================
-- GeoTransact: Full Transaction Lifecycle Migration
-- Run this in your Supabase SQL Editor
-- ============================================================

-- ── 1. posts: Add item_status enum column ──
DO $$ BEGIN
  CREATE TYPE item_status_enum AS ENUM ('available', 'pending', 'sold');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

ALTER TABLE public.posts
  ADD COLUMN IF NOT EXISTS item_status item_status_enum DEFAULT 'available' NOT NULL;

-- Backfill existing rows: mark completed as sold, rest as available
UPDATE public.posts SET item_status = 'sold'    WHERE is_completed = true OR status = 'completed';
UPDATE public.posts SET item_status = 'pending'  WHERE status = 'pending'  AND item_status = 'available';

-- ── 2. transactions table ──
CREATE TABLE IF NOT EXISTS public.transactions (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id       UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
  seller_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  buyer_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  final_price   NUMERIC(12, 2),
  completed_at  TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

-- Only the seller or buyer can see this transaction
CREATE POLICY "Participants can view their transactions"
  ON public.transactions FOR SELECT
  USING (auth.uid() = seller_id OR auth.uid() = buyer_id);

-- Only the seller can insert (they're the one who marks as sold)
CREATE POLICY "Seller can create transaction"
  ON public.transactions FOR INSERT
  WITH CHECK (auth.uid() = seller_id);

-- Admins can see all transactions
CREATE POLICY "Admins can view all transactions"
  ON public.transactions FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.users
      WHERE users.id = auth.uid() AND users.role = 'admin'
    )
  );

ALTER PUBLICATION supabase_realtime ADD TABLE public.transactions;

-- ── 3. Supabase RPC: mark_post_as_sold ──
-- Atomically marks a post as sold and logs the transaction
CREATE OR REPLACE FUNCTION public.mark_post_as_sold(
  p_post_id    UUID,
  p_buyer_id   UUID,
  p_final_price NUMERIC DEFAULT NULL
)
RETURNS UUID -- returns the new transaction id
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_seller_id UUID;
  v_transaction_id UUID;
BEGIN
  -- Verify caller is the seller
  SELECT user_id INTO v_seller_id FROM public.posts WHERE id = p_post_id;

  IF v_seller_id IS NULL THEN
    RAISE EXCEPTION 'Post not found';
  END IF;

  IF v_seller_id <> auth.uid() THEN
    RAISE EXCEPTION 'Only the seller can mark a post as sold';
  END IF;

  -- Mark post as sold
  UPDATE public.posts
  SET item_status = 'sold', is_completed = true, status = 'completed'
  WHERE id = p_post_id;

  -- Log the transaction
  INSERT INTO public.transactions (post_id, seller_id, buyer_id, final_price)
  VALUES (p_post_id, v_seller_id, p_buyer_id, p_final_price)
  RETURNING id INTO v_transaction_id;

  RETURN v_transaction_id;
END;
$$;

-- ── 4. Admin Dashboard View ──
-- NOTE: Run supabase_reports_schema.sql FIRST to create user_reports.
-- Then run this view creation separately in a new query tab:
--
-- CREATE OR REPLACE VIEW public.admin_reports_view AS
-- SELECT
--   r.report_id,
--   r.created_at,
--   r.reason_category,
--   r.description,
--   r.status,
--   reporter.full_name   AS reporter_name,
--   reporter_auth.email  AS reporter_email,
--   reported.full_name   AS reported_name,
--   reported_auth.email  AS reported_email
-- FROM public.user_reports r
-- LEFT JOIN auth.users AS reporter_auth ON reporter_auth.id = r.reporter_id
-- LEFT JOIN public.users AS reporter    ON reporter.id = r.reporter_id
-- LEFT JOIN auth.users AS reported_auth ON reported_auth.id = r.reported_user_id
-- LEFT JOIN public.users AS reported    ON reported.id = r.reported_user_id
-- ORDER BY r.created_at DESC;
--
-- GRANT SELECT ON public.admin_reports_view TO authenticated;
