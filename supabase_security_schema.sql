-- ============================================================
-- GeoTransact: Security Logging Schema
-- ============================================================

-- 1. Create security_logs table
CREATE TABLE IF NOT EXISTS public.security_logs (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    event_type    TEXT NOT NULL, -- 'login_success', 'login_failed', 'unauthorized_access', 'status_change'
    user_id       UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    user_email    TEXT,
    ip_address    TEXT,
    user_agent    TEXT,
    details       JSONB DEFAULT '{}'::jsonb,
    created_at    TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- 2. Enable RLS
ALTER TABLE public.security_logs ENABLE ROW LEVEL SECURITY;

-- 3. Only admins can view security logs
CREATE POLICY "Admins can view all security logs"
    ON public.security_logs FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.users
            WHERE users.id = auth.uid() AND users.role = 'admin'
        )
    );

-- 4. Anyone can insert (to allow logging login attempts before full auth)
-- In a production app, you'd use a service role or edge function for this.
CREATE POLICY "System can insert logs"
    ON public.security_logs FOR INSERT
    WITH CHECK (true);

-- 5. Helper function for security stats
CREATE OR REPLACE FUNCTION get_security_stats()
RETURNS JSON AS $$
DECLARE
    login_count INT;
    failed_count INT;
    api_estimate INT;
BEGIN
    SELECT count(*) INTO login_count FROM security_logs WHERE event_type = 'login_success' AND created_at > NOW() - INTERVAL '24 hours';
    SELECT count(*) INTO failed_count FROM security_logs WHERE event_type = 'login_failed' AND created_at > NOW() - INTERVAL '24 hours';
    
    -- API estimate based on total logs for the demo
    SELECT count(*) INTO api_estimate FROM security_logs WHERE created_at > NOW() - INTERVAL '24 hours';

    RETURN json_build_object(
        'logins_24h', login_count,
        'failed_attempts', failed_count,
        'api_calls', api_estimate * 12 -- simulated multiplier for demo
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
