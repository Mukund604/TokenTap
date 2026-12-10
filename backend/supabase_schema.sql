-- Privacy-First Token Notch Leaderboard Schema (Supabase / Postgres)
-- Stores ONLY aggregate counters, handle, streak, and hashed per-device write secret.

CREATE TABLE IF NOT EXISTS public.leaderboard_scores (
  device_id uuid PRIMARY KEY,
  write_token_hash text NOT NULL,
  handle text NOT NULL CHECK (char_length(handle) BETWEEN 2 AND 24),
  day_key date NOT NULL,
  today_tokens bigint NOT NULL DEFAULT 0 CHECK (today_tokens >= 0),
  week_tokens bigint NOT NULL DEFAULT 0 CHECK (week_tokens >= 0),
  month_tokens bigint NOT NULL DEFAULT 0 CHECK (month_tokens >= 0),
  today_active_tokens bigint NOT NULL DEFAULT 0 CHECK (today_active_tokens >= 0),
  week_active_tokens bigint NOT NULL DEFAULT 0 CHECK (week_active_tokens >= 0),
  month_active_tokens bigint NOT NULL DEFAULT 0 CHECK (month_active_tokens >= 0),
  streak_days integer NOT NULL DEFAULT 0 CHECK (streak_days >= 0),
  primary_model text NOT NULL DEFAULT 'AI',
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Enforce globally unique handles (case-insensitive)
CREATE UNIQUE INDEX IF NOT EXISTS uniq_leaderboard_handle_ci
  ON public.leaderboard_scores (lower(handle));

ALTER TABLE public.leaderboard_scores ENABLE ROW LEVEL SECURITY;

-- Public read-only view (never exposes write_token_hash)
CREATE OR REPLACE VIEW public.leaderboard_public AS
SELECT
  device_id,
  handle,
  day_key,
  CASE WHEN day_key = CURRENT_DATE THEN today_tokens ELSE 0 END AS today_tokens,
  week_tokens,
  month_tokens,
  CASE WHEN day_key = CURRENT_DATE THEN today_active_tokens ELSE 0 END AS today_active_tokens,
  week_active_tokens,
  month_active_tokens,
  streak_days,
  primary_model
FROM public.leaderboard_scores
ORDER BY month_tokens DESC
LIMIT 100;
