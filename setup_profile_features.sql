-- Add Trust and Verification fields to users table
ALTER TABLE users 
ADD COLUMN IF NOT EXISTS is_id_verified BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS is_phone_verified BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS is_f2f_verified BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS meetup_accuracy INTEGER DEFAULT 100,
ADD COLUMN IF NOT EXISTS vacation_mode BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS trade_preferences TEXT DEFAULT 'Open for any swap',
ADD COLUMN IF NOT EXISTS meetup_landmarks TEXT DEFAULT 'Public malls and parks',
ADD COLUMN IF NOT EXISTS social_links JSONB DEFAULT '{"facebook": null, "instagram": null, "linkedin": null}',
ADD COLUMN IF NOT EXISTS badges TEXT[] DEFAULT '{}';

-- Optional: Create a trigger to update meetup_accuracy or karma based on ratings (if needed later)
