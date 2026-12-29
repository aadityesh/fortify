# Fortify telemetry Worker

Receives the anonymous, opt-in usage reports the app sends and stores them
in Cloudflare D1. What a report contains, and what it never contains, is in
[docs/TELEMETRY.md](../docs/TELEMETRY.md).

- `POST /v1/report`: one JSON report. Answers `204` when stored, `400` when
  the report doesn't match the documented shape, `429` past 10 a minute from
  one address.
- Nothing about the request (IP, country, user agent) is stored; Worker logs
  are off.
- A daily cron deletes reports older than 400 days.

## Deploy

```sh
cd telemetry
npm install
npx wrangler login
npx wrangler d1 create fortify-telemetry      # put the printed database_id in wrangler.jsonc
npm run db:migrate                             # creates the reports table
npm run deploy                                 # serves https://telemetry.getfortify.app
```

The Worker is served only at `telemetry.getfortify.app` (a custom domain on
the getfortify.app zone; see `routes` in wrangler.jsonc). The workers.dev
address is off.

The app sends to `Telemetry.productionEndpoint` in
[Telemetry.swift](../Sources/AppLock/Services/Telemetry.swift):
`https://telemetry.getfortify.app/v1/report`.

## Try it locally

```sh
npm run db:migrate:local
npm run dev                                    # http://localhost:8787
```

Run a Debug build of Fortify with
`FORTIFY_TELEMETRY_URL=http://localhost:8787/v1/report` in the scheme's
environment, turn on sharing, and the opt-in report arrives right away.
Without that variable, Debug builds only log the report.

## Questions to ask the data

Run any of these with
`npx wrangler d1 execute fortify-telemetry --remote --command "<SQL>"`.

Active installs per day:

```sql
SELECT day, COUNT(DISTINCT install_id) AS installs
FROM reports GROUP BY day ORDER BY day DESC LIMIT 30;
```

Each install's latest report from the last 7 days (the base for "how many
people use X"):

```sql
WITH latest AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY install_id ORDER BY received_at DESC) AS n
  FROM reports WHERE day >= date('now', '-7 days')
)
SELECT json_extract(settings, '$.useTouchID') AS touch_id_on, COUNT(*) AS installs
FROM latest WHERE n = 1 GROUP BY touch_id_on;
```

Swap `$.useTouchID` for any setting: `$.lockShortcut`, `$.relockWhenLeaving`,
`$.awayLockMinutes`, `$.layout`, `$.touchID`, `$.accessibility`…

Versions, macOS and Apple silicon vs Intel (last 7 days):

```sql
SELECT app_version, os_version, arch, COUNT(DISTINCT install_id) AS installs
FROM reports WHERE day >= date('now', '-7 days')
GROUP BY 1, 2, 3 ORDER BY installs DESC;
```

How often each feature was used in the last 30 days:

```sql
SELECT key AS counter, SUM(value) AS total, COUNT(DISTINCT install_id) AS installs
FROM reports, json_each(reports.counters)
WHERE day >= date('now', '-30 days')
GROUP BY key ORDER BY total DESC;
```

Which kinds of apps people lock (latest report per install):

```sql
WITH latest AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY install_id ORDER BY received_at DESC) AS n
  FROM reports WHERE day >= date('now', '-7 days')
)
SELECT substr(key, 8) AS category, SUM(value) AS apps, COUNT(*) AS installs
FROM latest, json_each(latest.settings)
WHERE n = 1 AND key LIKE 'locked.%'
GROUP BY category ORDER BY apps DESC;
```

Opt-ins per week:

```sql
SELECT strftime('%Y-W%W', day) AS week, COUNT(*) AS opt_ins
FROM reports WHERE kind = 'opt_in' GROUP BY week ORDER BY week DESC;
```
