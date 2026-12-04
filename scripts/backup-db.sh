#!/usr/bin/env bash
set -euo pipefail

mkdir -p backups
DATE_STAMP="$(date -u +%Y-%m-%d)"

if [[ -n "${SUPABASE_DB_URL:-}" ]] && command -v supabase >/dev/null 2>&1; then
  OUT_FILE="backups/idropfood-${DATE_STAMP}.sql"
  supabase db dump --db-url "$SUPABASE_DB_URL" -f "$OUT_FILE"
elif [[ -n "${SUPABASE_DB_URL:-}" ]] && command -v pg_dump >/dev/null 2>&1; then
  OUT_FILE="backups/idropfood-${DATE_STAMP}.sql"
  pg_dump "$SUPABASE_DB_URL" --no-owner --no-acl -f "$OUT_FILE"
else
  OUT_FILE="backups/idropfood-${DATE_STAMP}.json"
  node -e '
    const fs = require("fs");
    const env = fs.existsSync(".env")
      ? Object.fromEntries(fs.readFileSync(".env","utf8").split(/\r?\n/).filter(l=>l && !l.startsWith("#") && l.includes("=")).map(l=>{const i=l.indexOf("="); return [l.slice(0,i).trim(), l.slice(i+1).trim()];}))
      : {};
    const token = process.env.SUPABASE_ACCESS_TOKEN || env.SUPABASE_ACCESS_TOKEN;
    const ref = process.env.SUPABASE_PROJECT_REF || env.SUPABASE_PROJECT_REF;
    if (!token || !ref) { console.error("Set SUPABASE_DB_URL (for pg_dump/supabase) or SUPABASE_ACCESS_TOKEN + SUPABASE_PROJECT_REF."); process.exit(1); }
    const url = `https://api.supabase.com/v1/projects/${ref}/database/query`;
    const headers = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
    const tables = ["plans","payment_settings","fixed_drop_windows","drop_windows","menu_items","users","admin_users","purchases","payment_proofs","payment_ai_verifications","bookings"];
    (async () => {
      const dump = { exported_at: new Date().toISOString(), project_ref: ref, tables: {} };
      for (const t of tables) {
        const r = await fetch(url, { method: "POST", headers, body: JSON.stringify({ query: `SELECT * FROM public.${t};` }) });
        dump.tables[t] = r.ok ? await r.json() : { error: r.status };
      }
      fs.writeFileSync(process.argv[1], JSON.stringify(dump, null, 2));
      console.log("Backup written:", process.argv[1], fs.statSync(process.argv[1]).size, "bytes");
    })();
  ' "$OUT_FILE"
  exit 0
fi

echo "Backup written: $OUT_FILE ($(wc -c < "$OUT_FILE") bytes)"
