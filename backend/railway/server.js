import http from "node:http";
import pg from "pg";

const { Pool } = pg;
// Return Postgres int8/bigint as JS numbers for Swift JSONDecoder/JSONSerialization
pg.types.setTypeParser(20, (val) => Number(val));
const port = Number(process.env.PORT || 8080);
const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_URL?.includes("railway.internal")
    ? false
    : { rejectUnauthorized: false },
});

async function ensureSchema() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS leaderboard_scores (
      device_id uuid PRIMARY KEY,
      write_token_hash text NOT NULL,
      handle text NOT NULL CHECK (char_length(handle) BETWEEN 2 AND 24),
      day_key date NOT NULL,
      today_tokens bigint NOT NULL DEFAULT 0 CHECK (today_tokens >= 0),
      week_tokens bigint NOT NULL DEFAULT 0 CHECK (week_tokens >= 0),
      month_tokens bigint NOT NULL DEFAULT 0 CHECK (month_tokens >= 0),
      today_active_tokens bigint NOT NULL DEFAULT 0 CHECK (today_active_tokens >= 0),
      week_active_tokens bigint NOT NULL DEFAULT 0 CHECK (week_active_tokens >= 0),
      month_active_tokens bigint NOT NULL DEFAULT 0 CHECK (month_active_tokens >= 0),
      streak_days integer NOT NULL DEFAULT 0 CHECK (streak_days >= 0),
      primary_model text NOT NULL DEFAULT 'AI',
      updated_at timestamptz NOT NULL DEFAULT now()
    );
  `);
  await pool.query(`
    CREATE UNIQUE INDEX IF NOT EXISTS uniq_leaderboard_handle_ci
      ON leaderboard_scores (lower(handle));
  `);
}

function sendJson(res, status, data, extraHeaders = {}) {
  const body = JSON.stringify(data);
  res.writeHead(status, {
    "Content-Type": "application/json",
    "Content-Length": Buffer.byteLength(body),
    ...extraHeaders,
  });
  res.end(body);
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let raw = "";
    req.on("data", (chunk) => {
      raw += chunk;
      if (raw.length > 32_768) {
        reject(new Error("Payload too large"));
      }
    });
    req.on("end", () => {
      try {
        resolve(JSON.parse(raw || "{}"));
      } catch (err) {
        reject(err);
      }
    });
    req.on("error", reject);
  });
}

await ensureSchema();

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === "GET" && req.url === "/health") {
      return sendJson(res, 200, { ok: true });
    }

    if (req.method === "GET") {
      const { rows } = await pool.query(`
        SELECT
          device_id::text AS device_id,
          handle,
          CASE WHEN day_key = CURRENT_DATE THEN today_tokens::bigint ELSE 0 END AS today_tokens,
          week_tokens::bigint AS week_tokens,
          month_tokens::bigint AS month_tokens,
          CASE WHEN day_key = CURRENT_DATE THEN today_active_tokens::bigint ELSE 0 END AS today_active_tokens,
          week_active_tokens::bigint AS week_active_tokens,
          month_active_tokens::bigint AS month_active_tokens,
          streak_days,
          primary_model
        FROM leaderboard_scores
        ORDER BY month_tokens DESC
        LIMIT 100
      `);
      return sendJson(res, 200, rows, { "Cache-Control": "public, max-age=15" });
    }

    if (req.method === "POST") {
      const body = await readJson(req);
      const {
        device_id,
        write_token_hash,
        handle,
        day_key,
        today_tokens = 0,
        week_tokens = 0,
        month_tokens = 0,
        today_active_tokens = 0,
        week_active_tokens = 0,
        month_active_tokens = 0,
        streak_days = 0,
        primary_model = "AI",
      } = body || {};

      if (!device_id || !write_token_hash || !handle || !day_key) {
        return sendJson(res, 400, { error: "Missing required fields" });
      }

      const handleCheck = await pool.query(
        "SELECT device_id::text AS device_id FROM leaderboard_scores WHERE lower(handle) = lower($1)",
        [handle]
      );
      if (handleCheck.rows[0] && handleCheck.rows[0].device_id !== device_id) {
        return sendJson(res, 409, { error: "Handle already taken" });
      }

      const deviceCheck = await pool.query(
        "SELECT write_token_hash FROM leaderboard_scores WHERE device_id = $1",
        [device_id]
      );
      if (
        deviceCheck.rows[0] &&
        deviceCheck.rows[0].write_token_hash !== write_token_hash
      ) {
        return sendJson(res, 403, { error: "Unauthorized device secret" });
      }

      await pool.query(
        `INSERT INTO leaderboard_scores (
           device_id, write_token_hash, handle, day_key,
           today_tokens, week_tokens, month_tokens,
           today_active_tokens, week_active_tokens, month_active_tokens,
           streak_days, primary_model, updated_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, now())
         ON CONFLICT (device_id) DO UPDATE SET
           handle = EXCLUDED.handle,
           day_key = EXCLUDED.day_key,
           today_tokens = EXCLUDED.today_tokens,
           week_tokens = EXCLUDED.week_tokens,
           month_tokens = EXCLUDED.month_tokens,
           today_active_tokens = EXCLUDED.today_active_tokens,
           week_active_tokens = EXCLUDED.week_active_tokens,
           month_active_tokens = EXCLUDED.month_active_tokens,
           streak_days = EXCLUDED.streak_days,
           primary_model = EXCLUDED.primary_model,
           updated_at = now()`,
        [
          device_id,
          write_token_hash,
          handle,
          day_key,
          today_tokens,
          week_tokens,
          month_tokens,
          today_active_tokens,
          week_active_tokens,
          month_active_tokens,
          streak_days,
          primary_model,
        ]
      );

      return sendJson(res, 200, { ok: true });
    }

    return sendJson(res, 405, { error: "Method Not Allowed" });
  } catch (err) {
    console.error(err);
    return sendJson(res, 500, { error: "Internal Server Error" });
  }
});

server.listen(port, "0.0.0.0", () => {
  console.log(`Leaderboard server listening on :${port}`);
});
