-- Schedule the send-daily-report Edge Function to run every day at 19:00
SELECT cron.schedule(
  'send-daily-report-job',
  '0 19 * * *',
  $$
  select net.http_post(
      url:='https://iwfucblrstdyyutvdzar.supabase.co/functions/v1/send-daily-report',
      headers:='{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml3ZnVjYmxyc3RkeXl1dHZkemFyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODcwMjQzNTYsImV4cCI6MjEwMjYwMDM1Nn0.tOmjHERBloMlyskiu4KbJZtAeYXEwJDHbdXV1I9mADU"}'::jsonb,
      body:='{}'::jsonb
  ) as request_id;
  $$
);
