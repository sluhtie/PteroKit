# report-server

Receives the opt-in [error reports](../docs/error-reports.md) of `pterokit.sh` at `https://pterokit.cc/report`.
A Cloudflare Worker with a D1 database; reports older than 90 days are deleted every night.

| File | What |
|---|---|
| `src/index.js` | The Worker: checks a report, stores it, answers with a report ID |
| `schema.sql` | The `reports` table |
| `wrangler.jsonc` | Route, database, rate limit (5 reports a minute per sender) and the nightly cleanup |

## Deploying

```bash
npx wrangler d1 create pterokit-reports          # once; put the database_id into wrangler.jsonc
npx wrangler d1 execute pterokit-reports --remote --file schema.sql
npx wrangler deploy
```

The redirect rules of the `pterokit.cc` zone must leave the path `/report` alone, otherwise reports are
redirected to GitHub before they reach the Worker.

## Reading reports

In the Cloudflare dashboard: Storage & databases -> D1 -> `pterokit-reports` -> Console. Useful queries:

```sql
-- newest reports
SELECT id, created_at, pterokit, command, target, stage, os, message FROM reports ORDER BY created_at DESC LIMIT 20;

-- where runs fail most often
SELECT stage, os, count(*) AS n FROM reports GROUP BY stage, os ORDER BY n DESC;

-- one report in full, by the ID a user gave you
SELECT * FROM reports WHERE id = 'a19d12c812';
```
