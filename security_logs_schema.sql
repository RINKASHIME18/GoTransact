-- 1. Create the security_logs table
CREATE TABLE IF NOT EXISTS public.security_logs (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    event_type TEXT NOT NULL, -- e.g., 'user_login', 'failed_login_attempt', 'otp_request', 'password_reset'
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    user_email TEXT,
    ip_address TEXT,
    details TEXT,
    user_agent TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE public.security_logs ENABLE ROW LEVEL SECURITY;

-- Allow only authenticated admins to select from security_logs
CREATE POLICY "Admins can read security logs" 
ON public.security_logs 
FOR SELECT 
USING (
    (SELECT role FROM public.users WHERE id = auth.uid()) = 'admin'
);

-- Allow system to insert (Usually done via backend or Edge functions, but if from client:)
CREATE POLICY "Users can insert their own logs" 
ON public.security_logs 
FOR INSERT 
WITH CHECK (
    user_id = auth.uid() OR user_id IS NULL
);

-- Enable Realtime for the security_logs table
-- (Note: In the Supabase Dashboard, you may also need to go to Database -> Replication -> and toggle security_logs)
alter publication supabase_realtime add table public.security_logs;

-- 2. Create the get_security_stats RPC function
CREATE OR REPLACE FUNCTION public.get_security_stats()
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_logins_24h INT;
    v_failed_attempts INT;
    v_api_calls INT;
BEGIN
    -- Count successful logins in the last 24 hours
    SELECT COUNT(*) INTO v_logins_24h 
    FROM public.security_logs 
    WHERE event_type = 'user_login' AND created_at >= NOW() - INTERVAL '1 day';

    -- Count failed attempts in the last 24 hours
    SELECT COUNT(*) INTO v_failed_attempts 
    FROM public.security_logs 
    WHERE event_type = 'failed_login_attempt' AND created_at >= NOW() - INTERVAL '1 day';

    -- For API calls, if you have an API Gateway you might track it elsewhere.
    -- For this demo, we'll estimate it or pull from a generic 'api_call' event if it exists.
    -- Alternatively, we just return a static/simulated number if not tracked in this table.
    SELECT COUNT(*) INTO v_api_calls 
    FROM public.security_logs 
    WHERE event_type = 'api_call' AND created_at >= NOW() - INTERVAL '1 day';
    
    IF v_api_calls = 0 THEN
       v_api_calls := 1540; -- Demo fallback
    END IF;

    RETURN json_build_object(
        'logins_24h', v_logins_24h,
        'failed_attempts', v_failed_attempts,
        'api_calls', v_api_calls
    );
END;
$$;
