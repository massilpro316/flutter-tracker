import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { corsHeaders } from '../_shared/cors.ts'

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { package_name, current_version } = await req.json()

    if (!package_name || !current_version) {
      throw new Error('Missing package_name or current_version')
    }

    // Fetch changelog HTML from pub.dev
    const res = await fetch(`https://pub.dev/packages/${package_name}/changelog`)
    if (!res.ok) {
      throw new Error(`Failed to fetch changelog for ${package_name}`)
    }
    const html = await res.text()

    // pub.dev uses <h2 class="title"> or <h2 class="changelog-version hash-header">
    // We'll split the HTML by <h2... to get chunks
    const chunks = html.split(/<h2[^>]*>/i)
    
    const diffArray: {version: string, changes: string[]}[] = []

    // We skip the first chunk (it's the header/meta stuff before the first <h2>)
    for (let i = 1; i < chunks.length; i++) {
      const chunk = chunks[i]
      
      // Extract the version from the <h2> text. e.g. "6.1.5</h2>..."
      const endH2Idx = chunk.indexOf('</h2>')
      if (endH2Idx === -1) continue

      let versionText = chunk.substring(0, endH2Idx).trim()
      // Remove any inner HTML from version text (like span tags)
      versionText = versionText.replace(/<[^>]+>/g, '').trim()

      const contentHtml = chunk.substring(endH2Idx + 5)
      
      // If we hit the current_version, we stop collecting!
      if (versionText === current_version) {
        break;
      }

      // Clean the HTML to Plain Text for Flutter
      let plainContent = contentHtml
        .replace(/<\/p>/gi, '\n')
        .replace(/<br\s*\/?>/gi, '\n')
        .replace(/<\/li>/gi, '\n')
        .replace(/<li>/gi, '- ')
        .replace(/<[^>]+>/g, '') // Strip remaining tags
        .replace(/&quot;/g, '"')
        .replace(/&amp;/g, '&')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/&#39;/g, "'")
      
      // Extract bullet points
      const changesList = plainContent.split('\n').map(l => l.trim().replace(/^- /, '').replace(/^• /, '')).filter(l => l.length > 0)
      
      if (changesList.length > 0) {
        diffArray.push({
          version: versionText,
          changes: changesList
        })
      }
    }

    return new Response(JSON.stringify({ diff: diffArray }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 400,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  }
})
