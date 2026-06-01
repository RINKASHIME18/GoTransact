-- 1. Chat Sessions — tracks meetup proposal state per chat
CREATE TABLE IF NOT EXISTS chat_sessions (
  chat_id TEXT PRIMARY KEY,
  -- same as post_id (the shared deal)
  user_a UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  meeting_active BOOLEAN DEFAULT FALSE,
  meetup_proposer_id UUID REFERENCES auth.users(id),
  meetup_accepted BOOLEAN DEFAULT FALSE,
  proposed_at TIMESTAMPTZ,
  accepted_at TIMESTAMPTZ,
  meetup_cancelled_at TIMESTAMPTZ,
  meetup_cancel_reason TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);
-- RLS: Only the two participants can read/write their session
ALTER TABLE chat_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants can view session" ON chat_sessions FOR
SELECT USING (
    auth.uid() = user_a
    OR auth.uid() = user_b
  );
CREATE POLICY "Participants can upsert session" ON chat_sessions FOR
INSERT WITH CHECK (
    auth.uid() = user_a
    OR auth.uid() = user_b
  );
CREATE POLICY "Participants can update session" ON chat_sessions FOR
UPDATE USING (
    auth.uid() = user_a
    OR auth.uid() = user_b
  );
-- Enable Realtime on chat_sessions
ALTER PUBLICATION supabase_realtime
ADD TABLE chat_sessions;
-- 2. Meetup Sessions — ephemeral live GPS coordinates (cleared on cancel)
CREATE TABLE IF NOT EXISTS meetup_sessions (
  chat_id TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  lat DOUBLE PRECISION NOT NULL,
  lng DOUBLE PRECISION NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (chat_id, user_id)
);
-- RLS: Only the two participants sharing a chat can read each other's location
ALTER TABLE meetup_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Chat participants can view locations" ON meetup_sessions FOR
SELECT USING (
    EXISTS (
      SELECT 1
      FROM chat_sessions cs
      WHERE cs.chat_id = meetup_sessions.chat_id
        AND cs.meeting_active = TRUE
        AND (
          cs.user_a = auth.uid()
          OR cs.user_b = auth.uid()
        )
    )
  );
CREATE POLICY "Users can upsert own location" ON meetup_sessions FOR
INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update own location" ON meetup_sessions FOR
UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Users can delete own location" ON meetup_sessions FOR DELETE USING (auth.uid() = user_id);
-- Enable Realtime on meetup_sessions
ALTER PUBLICATION supabase_realtime
ADD TABLE meetup_sessions;
-- 3. Add message_type column to messages (if not already there)
ALTER TABLE messages
ADD COLUMN IF NOT EXISTS message_type TEXT DEFAULT 'text';
-- Possible values: 'text' | 'meetup_request' | 'meetup_active' | 'meetup_declined'