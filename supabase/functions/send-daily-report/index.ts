import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { corsHeaders } from '../_shared/cors.ts'

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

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

    let htmlContent = `<h2>Daily Package Health Report</h2>`
    let emailSubject = ''

    if (!badPackages || badPackages.length === 0) {
      emailSubject = `✅ Package Health Alert - All packages are up to date!`
      htmlContent += `<p>Great news! All of your packages across all your tracked projects are completely up to date and perfectly healthy.</p>`
    } else {
      emailSubject = `⚠️ Package Health Alert - ${badPackages.length} packages need attention`
      htmlContent += `<p>The following packages require attention:</p>`

      // Group by project_id
      const grouped: Record<string, any[]> = {}
      badPackages.forEach(pkg => {
        if (!grouped[pkg.project_id]) {
          grouped[pkg.project_id] = []
        }
        grouped[pkg.project_id].push(pkg)
      })

      for (const [projectId, pkgs] of Object.entries(grouped)) {
        htmlContent += `<h3>Project: <code>${projectId}</code></h3><ul>`
        pkgs.forEach((pkg) => {
          const pubLink = `https://pub.dev/packages/${pkg.package_name}`;
          htmlContent += `<li><a href="${pubLink}"><b>${pkg.package_name}</b></a> (v${pkg.version}) - Status: <strong style="color: red;">${pkg.health_status.toUpperCase()}</strong></li>`
        })
        htmlContent += `</ul>`
      }
      
      htmlContent += `<p>Please check your Flutter Tracker Dashboard for more details.</p>`
    }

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
        subject: emailSubject,
        html: htmlContent,
      }),
    })

    const resData = await res.json()

    return new Response(JSON.stringify({ message: 'Report sent!', resData }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  }
})
