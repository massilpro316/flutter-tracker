import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

serve(async (req) => {
  try {
    // Initialize Supabase Client
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    // Query packages that need attention
    const { data: badPackages, error } = await supabase
      .from('project_dependencies')
      .select('package_name, version, health_status, project_id')
      .in('health_status', ['breaking', 'minor', 'outdated', 'discontinued'])

    if (error) throw error

    if (!badPackages || badPackages.length === 0) {
      return new Response(JSON.stringify({ message: 'No bad packages to report.' }), {
        headers: { 'Content-Type': 'application/json' },
      })
    }

    // Build the email content
    let htmlContent = `<h2>Daily Package Health Report</h2>`
    htmlContent += `<p>The following packages in your projects require attention:</p><ul>`

    badPackages.forEach((pkg) => {
      htmlContent += `<li><b>${pkg.package_name}</b> (v${pkg.version}) in project <code>${pkg.project_id}</code> - Status: <strong style="color: red;">${pkg.health_status.toUpperCase()}</strong></li>`
    })
    htmlContent += `</ul><p>Please check your Flutter Tracker Dashboard for more details.</p>`

    // Send email using Resend
    const RESEND_API_KEY = Deno.env.get('RESEND_API_KEY')
    if (!RESEND_API_KEY) {
      throw new Error('RESEND_API_KEY is not configured in Supabase secrets.')
    }

    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${RESEND_API_KEY}`,
      },
      body: JSON.stringify({
        from: 'FlutterTracker <onboarding@resend.dev>',
        to: ['massilattaf04@gmail.com'],
        subject: `⚠️ Package Health Alert - ${badPackages.length} packages need attention`,
        html: htmlContent,
      }),
    })

    const resData = await res.json()

    return new Response(JSON.stringify({ message: 'Report sent!', resData }), {
      headers: { 'Content-Type': 'application/json' },
    })
  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    })
  }
})
