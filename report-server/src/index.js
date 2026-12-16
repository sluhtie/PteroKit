// PteroKit error reports: https://pterokit.cc/report
//
// POST: pterokit.sh sends one report after a failed run, only when the user agreed.
//       Stores the fields below and answers with a short report ID.
// GET:  explains what this address is for.
//
// What is stored is exactly what the script showed the user before sending. The
// sender's IP address is used for the rate limit only and is never stored.

const FIELDS = {
  pterokit: 32,
  command: 32,
  target: 32,
  stage: 64,
  os: 128,
  arch: 32,
  panel: 64,
  panel_target: 64,
  wings: 64,
  php: 32,
  webserver: 32,
  message: 1000,
  log: 16000,
};
const MAX_BODY = 32 * 1024;
const KEEP_DAYS = 90;

const INFO = `PteroKit error reports

When a PteroKit run fails, the script can send a short anonymous report here,
but only after showing it to you and asking first.

What is sent and how to turn it off:
https://github.com/sluhtie/PteroKit/blob/main/docs/error-reports.md
`;

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });

const count = (v) => (Number.isInteger(v) && v >= 0 && v < 1e6 ? v : null);

export async function handleReport(request, env) {
  if (request.method === "GET" || request.method === "HEAD") {
    return new Response(INFO, { headers: { "content-type": "text/plain; charset=utf-8" } });
  }
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405, headers: { allow: "GET, POST" } });
  }

  if (env.LIMITER) {
    const { success } = await env.LIMITER.limit({ key: request.headers.get("cf-connecting-ip") || "unknown" });
    if (!success) return json({ error: "Too many reports, try again in a minute." }, 429);
  }

  if (Number(request.headers.get("content-length") || 0) > MAX_BODY) return json({ error: "Report too large." }, 413);
  const raw = await request.text();
  if (raw.length > MAX_BODY) return json({ error: "Report too large." }, 413);

  let data;
  try {
    data = JSON.parse(raw);
  } catch {
    return json({ error: "Not valid JSON." }, 400);
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) return json({ error: "Expected a JSON object." }, 400);

  const row = {};
  for (const [key, max] of Object.entries(FIELDS)) {
    row[key] = typeof data[key] === "string" && data[key] !== "" ? data[key].slice(0, max) : null;
  }
  if (!row.pterokit || !row.command || !row.message) {
    return json({ error: "pterokit, command and message are required." }, 400);
  }
  row.exit_code = count(data.exit_code);
  row.line = count(data.line);

  const id = crypto.randomUUID().replaceAll("-", "").slice(0, 10);
  const columns = ["id", ...Object.keys(FIELDS), "exit_code", "line"];
  const values = [id, ...Object.keys(FIELDS).map((k) => row[k]), row.exit_code, row.line];
  await env.DB.prepare(
    `INSERT INTO reports (${columns.join(", ")}) VALUES (${columns.map(() => "?").join(", ")})`
  )
    .bind(...values)
    .run();

  return json({ id }, 201);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== "/report") return new Response("Not found", { status: 404 });
    return handleReport(request, env);
  },

  // Daily: delete reports older than KEEP_DAYS
  async scheduled(controller, env) {
    await env.DB.prepare("DELETE FROM reports WHERE created_at < datetime('now', ?)").bind(`-${KEEP_DAYS} days`).run();
  },
};
