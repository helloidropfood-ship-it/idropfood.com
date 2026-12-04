# Weekly Manual Backup

Run `SUPABASE_DB_URL="postgresql://..." bash scripts/backup-db.sh` once a week to write a dated SQL dump to `backups/` (or run `bash scripts/backup-db.sh` with `.env` `SUPABASE_ACCESS_TOKEN` for a JSON table export).
Database dumps do not include Storage files; export the `payment_proofs` bucket separately via the Supabase Dashboard (Storage -> `payment_proofs` -> Download) or `supabase storage cp -r ss:///payment_proofs backups/payment_proofs-$(date +%F)`.
Keep all files in `backups/` local only; `backups/` is gitignored and must never be committed.
