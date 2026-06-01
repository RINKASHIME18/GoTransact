-- admin_user_action.sql
-- RPC that updates a user's account_status, optional suspension timestamp, and logs the action atomically
CREATE OR REPLACE FUNCTION public.admin_user_action(
    p_user_id uuid,
    p_status text,
    p_event_type text,
    p_reason text,
    p_suspended_until timestamp with time zone DEFAULT NULL,
    p_days int DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- 1️⃣ Update the user's profile status (and optional suspension date)
  UPDATE public.profiles
  SET account_status = p_status,
      suspended_until = COALESCE(p_suspended_until, suspended_until)
  WHERE id = p_user_id;

  -- 2️⃣ Insert a security log entry with details
  INSERT INTO public.security_logs (
    event_type,
    user_id,
    user_email,
    ip_address,
    user_agent,
    created_at,
    details
  ) VALUES (
    p_event_type,
    p_user_id,
    (SELECT email FROM auth.users WHERE id = p_user_id),
    '127.0.0.1',                -- mock IP; replace with real admin IP if available
    'admin_panel',                -- mock user‑agent
    NOW(),
    CASE
      WHEN p_status = 'suspended' AND p_days IS NOT NULL THEN
        'Suspended for ' || p_days || ' days. Reason: ' || p_reason
      ELSE
        p_reason
    END
  );
END;
$$;
