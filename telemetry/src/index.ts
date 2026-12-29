/**
 * Fortify telemetry: receives the anonymous, opt-in usage reports the app
 * sends (docs/TELEMETRY.md) and stores them in D1.
 *
 * Stored per report: the random install ID, app/macOS version, CPU type,
 * settings snapshot and feature counters. Not stored: IP address, country,
 * user agent or any other request detail. Rows older than 400 days are
 * deleted every day.
 */

interface RateLimiter {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}

export interface Env {
  DB: D1Database;
  LIMITER: RateLimiter;
}

const MAX_BODY_BYTES = 16 * 1024;
const MAX_KEYS = 80;
const MAX_COUNT = 1_000_000;
const RETENTION_DAYS = 400;

const KINDS = new Set(["opt_in", "daily"]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const KEY = /^[A-Za-z][A-Za-z0-9_.]{0,47}$/;
const SHORT_TEXT = /^[A-Za-z0-9_.\-]{1,32}$/;
const VERSION = /^[0-9A-Za-z.\-]{1,24}$/;
const ARCHES = new Set(["arm64", "x86_64"]);

type SettingValue = boolean | number | string;

interface Report {
  schema: number;
  kind: string;
  installID: string;
  appVersion: string;
  build: string;
  os: string;
  arch: string;
  settings: Record<string, SettingValue>;
  counters: Record<string, number>;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname !== "/v1/report") return text("Not found", 404);
    if (request.method !== "POST") return text("Method not allowed", 405, { Allow: "POST" });

    // The IP is only a rate-limit key, held in memory by Cloudflare; never stored.
    const ip = request.headers.get("cf-connecting-ip") ?? "unknown";
    if (!(await env.LIMITER.limit({ key: ip })).success) return text("Too many requests", 429);

    const declared = Number(request.headers.get("content-length") ?? "0");
    if (declared > MAX_BODY_BYTES) return text("Too large", 413);
    const body = await request.text();
    if (body.length > MAX_BODY_BYTES) return text("Too large", 413);

    let parsed: unknown;
    try {
      parsed = JSON.parse(body);
    } catch {
      return text("Invalid JSON", 400);
    }
    const report = validate(parsed);
    if (typeof report === "string") return text(report, 400);

    const now = new Date();
    // A resend on the same day (the app didn't hear back) replaces the earlier row:
    // it carries the same counts plus any new ones.
    await env.DB.prepare(
      `INSERT INTO reports
         (day, received_at, install_id, kind, schema, app_version, build, os_version, arch, settings, counters)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
       ON CONFLICT (install_id, day, kind) DO UPDATE SET
         received_at = excluded.received_at, schema = excluded.schema,
         app_version = excluded.app_version, build = excluded.build,
         os_version = excluded.os_version, arch = excluded.arch,
         settings = excluded.settings, counters = excluded.counters`
    )
      .bind(
        now.toISOString().slice(0, 10),
        now.toISOString(),
        report.installID,
        report.kind,
        report.schema,
        report.appVersion,
        report.build,
        report.os,
        report.arch,
        JSON.stringify(report.settings),
        JSON.stringify(report.counters)
      )
      .run();

    return new Response(null, { status: 204 });
  },

  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    await env.DB.prepare(`DELETE FROM reports WHERE day < date('now', ?1)`)
      .bind(`-${RETENTION_DAYS} days`)
      .run();
  },
} satisfies ExportedHandler<Env>;

/** Accepts only the documented shape; anything else is rejected, not trimmed. */
export function validate(input: unknown): Report | string {
  if (!isObject(input)) return "Expected an object";
  const { schema, kind, installID, appVersion, build, os, arch, settings, counters } = input;

  if (schema !== 1) return "Unknown schema";
  if (typeof kind !== "string" || !KINDS.has(kind)) return "Bad kind";
  if (typeof installID !== "string" || !UUID.test(installID)) return "Bad installID";
  for (const [name, value] of [["appVersion", appVersion], ["build", build], ["os", os]] as const) {
    if (typeof value !== "string" || !VERSION.test(value)) return `Bad ${name}`;
  }
  if (typeof arch !== "string" || !ARCHES.has(arch)) return "Bad arch";

  if (!isObject(settings)) return "Bad settings";
  const settingEntries = Object.entries(settings);
  if (settingEntries.length > MAX_KEYS) return "Too many settings";
  for (const [key, value] of settingEntries) {
    if (!KEY.test(key)) return `Bad setting name ${key}`;
    const ok =
      typeof value === "boolean" ||
      (typeof value === "number" && Number.isInteger(value) && value >= 0 && value <= MAX_COUNT) ||
      (typeof value === "string" && SHORT_TEXT.test(value));
    if (!ok) return `Bad setting ${key}`;
  }

  if (!isObject(counters)) return "Bad counters";
  const counterEntries = Object.entries(counters);
  if (counterEntries.length > MAX_KEYS) return "Too many counters";
  for (const [key, value] of counterEntries) {
    if (!KEY.test(key)) return `Bad counter name ${key}`;
    if (typeof value !== "number" || !Number.isInteger(value) || value < 0 || value > MAX_COUNT) {
      return `Bad counter ${key}`;
    }
  }

  return {
    schema,
    kind,
    installID,
    appVersion: appVersion as string,
    build: build as string,
    os: os as string,
    arch,
    settings: settings as Record<string, SettingValue>,
    counters: counters as Record<string, number>,
  };
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function text(message: string, status: number, headers: Record<string, string> = {}): Response {
  return new Response(message, { status, headers: { "Content-Type": "text/plain", ...headers } });
}
