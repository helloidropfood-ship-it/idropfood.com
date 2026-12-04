-- 1. Add missing Day Drop row to public.fixed_drop_windows
INSERT INTO public.fixed_drop_windows (window_name, subtitle, display_time, description, display_order)
SELECT
  'Day Drop',
  'Morning & Afternoon Shifts',
  '12:30 PM – 2:00 PM',
  'Cutoff locks at 8:00 PM the previous day. Perfect lunch drop-off for standard day shifts, operations leads, and management.',
  1
WHERE NOT EXISTS (
  SELECT 1 FROM public.fixed_drop_windows WHERE window_name = 'Day Drop'
);

-- 2. Idempotent function to ensure future drop_windows exist
CREATE OR REPLACE FUNCTION public.ensure_drop_windows(days_ahead int DEFAULT 28)
RETURNS int
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Karachi')::date;
  v_date date;
  v_win record;
  v_start time;
  v_end time;
  v_cutoff timestamptz;
  v_inserted int := 0;
  v_row_count int := 0;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.admin_users WHERE auth_user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Only admins can run ensure_drop_windows';
  END IF;

  FOR d_offset IN 0..days_ahead LOOP
    v_date := v_today + d_offset;
    -- 8:00 PM Asia/Karachi the day before the drop
    v_cutoff := ((v_date - 1) + time '20:00:00') AT TIME ZONE 'Asia/Karachi';

    FOR v_win IN
      SELECT window_name FROM public.fixed_drop_windows ORDER BY display_order
    LOOP
      IF v_win.window_name = 'Day Drop' THEN
        v_start := time '12:30:00';
        v_end := time '14:00:00';
      ELSIF v_win.window_name = 'Night Drop' THEN
        v_start := time '22:30:00';
        v_end := time '00:00:00';
      ELSE
        v_start := time '12:30:00';
        v_end := time '14:00:00';
      END IF;

      INSERT INTO public.drop_windows (
        date, window_name, start_time, end_time, capacity, booked_count, cutoff_time, status, active
      )
      VALUES (
        v_date, v_win.window_name, v_start, v_end, 20, 0, v_cutoff, 'open', true
      )
      ON CONFLICT (date, window_name) DO NOTHING;

      GET DIAGNOSTICS v_row_count = ROW_COUNT;
      v_inserted := v_inserted + v_row_count;
    END LOOP;
  END LOOP;

  RETURN v_inserted;
END;
$$;

REVOKE ALL ON FUNCTION public.ensure_drop_windows(int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_drop_windows(int) TO authenticated, service_role;

-- 3. Seed next 28 days immediately
SELECT public.ensure_drop_windows(28);

-- 4. Enable pg_cron and schedule nightly at 00:15 Asia/Karachi (19:15 UTC)
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule('ensure-drop-windows')
WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'ensure-drop-windows');

SELECT cron.schedule(
  'ensure-drop-windows',
  '15 19 * * *',
  $$SELECT public.ensure_drop_windows(28)$$
);

-- 5. Allow application/pdf in payment_proofs bucket
UPDATE storage.buckets
SET allowed_mime_types = ARRAY[
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
  'image/heic',
  'application/pdf'
]
WHERE id = 'payment_proofs';
