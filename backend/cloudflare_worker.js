/**
 * Cloudflare Worker + D1 Privacy-First Leaderboard API
 * Routes:
 *   POST /  -> Upserts score for device_id; enforces case-insensitive handle uniqueness (409 on conflict)
 *   GET  /  -> Returns top 100 public rows (never returns write_token_hash)
 */
export default {
  async fetch(request, env) {
    if (request.method === "GET") {
      const today = new Date().toISOString().slice(0, 10);
      const { results } = await env.DB.prepare(
        `SELECT device_id, handle,
                CASE WHEN day_key = ? THEN today_tokens ELSE 0 END AS today_tokens,
                week_tokens, month_tokens,
                CASE WHEN day_key = ? THEN today_active_tokens ELSE 0 END AS today_active_tokens,
                week_active_tokens, month_active_tokens,
                streak_days, primary_model
         FROM leaderboard_scores
         ORDER BY month_tokens DESC
         LIMIT 100`
      ).bind(today, today).all();

      return Response.json(results, {
        headers: { "Cache-Control": "public, max-age=15" }
      });
    }

    if (request.method === "POST") {
      const body = await request.json();
      const {
        device_id, write_token_hash, handle, day_key,
        today_tokens = 0, week_tokens = 0, month_tokens = 0,
        today_active_tokens = 0, week_active_tokens = 0, month_active_tokens = 0,
        streak_days = 0, primary_model = "AI"
      } = body || {};

      if (!device_id || !write_token_hash || !handle || !day_key) {
        return Response.json({ error: "Missing required fields" }, { status: 400 });
      }

      const existingHandle = await env.DB.prepare(
        "SELECT device_id, write_token_hash FROM leaderboard_scores WHERE lower(handle) = lower(?)"
      ).bind(handle).first();

      if (existingHandle && existingHandle.device_id !== device_id) {
        return Response.json({ error: "Handle already taken" }, { status: 409 });
      }

      const existingDevice = await env.DB.prepare(
        "SELECT write_token_hash FROM leaderboard_scores WHERE device_id = ?"
      ).bind(device_id).first();

      if (existingDevice && existingDevice.write_token_hash !== write_token_hash) {
        return Response.json({ error: "Unauthorized device secret" }, { status: 403 });
      }

      await env.DB.prepare(
        `INSERT INTO leaderboard_scores (
           device_id, write_token_hash, handle, day_key,
           today_tokens, week_tokens, month_tokens,
           today_active_tokens, week_active_tokens, month_active_tokens,
           streak_days, primary_model, updated_at
         ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, datetime('now'))
         ON CONFLICT(device_id) DO UPDATE SET
           handle = excluded.handle,
           day_key = excluded.day_key,
           today_tokens = excluded.today_tokens,
           week_tokens = excluded.week_tokens,
           month_tokens = excluded.month_tokens,
           today_active_tokens = excluded.today_active_tokens,
           week_active_tokens = excluded.week_active_tokens,
           month_active_tokens = excluded.month_active_tokens,
           streak_days = excluded.streak_days,
           primary_model = excluded.primary_model,
           updated_at = datetime('now')`
      ).bind(
        device_id, write_token_hash, handle, day_key,
        today_tokens, week_tokens, month_tokens,
        today_active_tokens, week_active_tokens, month_active_tokens,
        streak_days, primary_model
      ).run();

      return Response.json({ ok: true });
    }

    return new Response("Method Not Allowed", { status: 405 });
  }
};
