import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const supabaseUrl = Deno.env.get('SUPABASE_URL') || 'YOUR_SUPABASE_URL';
const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') || 'YOUR_SUPABASE_SERVICE_ROLE_KEY';

const supabase = createClient(supabaseUrl, supabaseKey);

function getVersionDiff(current: string, latest: string): string {
  const parseVer = (v: string) => v.replace(/^[^0-9]+/, '').split('-')[0].split('.').map(s => parseInt(s, 10));
  const [cMajor = 0, cMinor = 0] = parseVer(current);
  const [lMajor = 0, lMinor = 0] = parseVer(latest);

  if (lMajor > cMajor) return 'breaking';
  if (lMajor === 0 && cMajor === 0 && lMinor > cMinor) return 'breaking'; // 0.x version bumps are breaking
  if (lMinor > cMinor) return 'minor';
  return 'up_to_date';
}

Deno.serve(async (req) => {
  try {
    // Query the project_dependencies table to get packages
    const { data: deps, error: fetchError } = await supabase
      .from('project_dependencies')
      .select('id, package_name, version');

    if (fetchError) throw fetchError;

    for (const dep of deps || []) {
      const { id, package_name: pkg, version: currentVersion } = dep;

      if (!pkg) continue;

      // Fetch package info from pub.dev
      const response = await fetch(`https://pub.dev/api/packages/${pkg}`);
      if (!response.ok) continue;

      const data = await response.json();
      const latestVersion = data.latest?.version;
      const isDiscontinued = data.isDiscontinued || false;
      const lastPublished = data.latest?.published;

      // Fetch score/metrics info
      const scoreResponse = await fetch(`https://pub.dev/api/packages/${pkg}/score`);
      let pubPoints = null;
      let likes = null;
      let isFlutterFavorite = false;
      let supportedPlatforms: string[] = [];

      if (scoreResponse.ok) {
        const scoreData = await scoreResponse.json();
        pubPoints = scoreData.grantedPoints;
        likes = scoreData.likeCount;
        
        const tags = scoreData.tags || [];
        isFlutterFavorite = tags.includes('is:flutter-favorite');
        
        // Extract platforms like 'platform:android', 'platform:ios'
        supportedPlatforms = tags
          .filter((t: string) => t.startsWith('platform:'))
          .map((t: string) => t.replace('platform:', ''));
      }

      let healthStatus = 'up_to_date';

      // Calculate health_status
      if (isDiscontinued) {
        healthStatus = 'discontinued';
      } else if (currentVersion && latestVersion && currentVersion !== latestVersion) {
        healthStatus = getVersionDiff(currentVersion, latestVersion);
      }

      // Update the project_dependencies table
      await supabase
        .from('project_dependencies')
        .update({ 
          health_status: healthStatus,
          pub_points: pubPoints,
          likes: likes,
          is_flutter_favorite: isFlutterFavorite,
          last_published: lastPublished,
          supported_platforms: supportedPlatforms
        })
        .eq('id', id);
    }

    return new Response(JSON.stringify({ success: true, message: "Packages scanned successfully" }), {
      headers: { 'Content-Type': 'application/json' },
    });
  } catch (error: any) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }
});
