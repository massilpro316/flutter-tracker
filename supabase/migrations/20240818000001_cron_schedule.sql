-- Enable pg_cron and pg_net if not already enabled
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;

-- Schedule the edge function `scan-packages` to run every 6 hours
SELECT cron.schedule(
    'invoke-scan-packages-every-6-hours',
    '0 */6 * * *',
    $$
    SELECT net.http_post(
        url := 'https://iwfucblrstdyyutvdzar.supabase.co/functions/v1/scan-packages',
        headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml3ZnVjYmxyc3RkeXl1dHZkemFyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODcwMjQzNTYsImV4cCI6MjEwMjYwMDM1Nn0.tOmjHERBloMlyskiu4KbJZtAeYXEwJDHbdXV1I9mADU"}'::jsonb
    );
    $$
);
