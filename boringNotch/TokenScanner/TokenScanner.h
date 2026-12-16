#ifndef TOKEN_SCANNER_H
#define TOKEN_SCANNER_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int64_t day_start_epoch;
    int64_t total;
    int64_t active_total;
    int64_t claude;
    int64_t codex;
    int64_t antigravity;
    double cost_usd;
} CDailyTokenBucket;

typedef struct {
    int64_t today_tokens;
    int64_t today_active_tokens;
    int64_t today_claude;
    int64_t today_codex;
    int64_t today_antigravity;
    int32_t today_cache_hit_percent;
    int64_t week_tokens;
    int64_t week_active_tokens;
    int64_t month_tokens;
    int64_t month_active_tokens;
    double today_cost_usd;
    double week_cost_usd;
    double month_cost_usd;
    char top_model[32];
    int64_t five_hour_tokens;
    int64_t five_hour_weighted;
    int64_t earliest_five_hour_epoch; // 0 if none
    int64_t learned_five_hour_limit;  // 0 if none
    int32_t streak_days;
    int32_t scanned_file_count;
    CDailyTokenBucket series30[30];
} CTokenScanResult;

typedef struct {
    int32_t model_kind;
    double input_per_m;
    double output_per_m;
    double cache_create_per_m;
    double cache_read_per_m;
} CModelRateOverride;

/// Updates per-1M-token USD rates from live pricing feeds (thread-safe).
void token_scanner_set_rates(const CModelRateOverride *rates, int32_t count);

/// Incrementally scans Claude Code, Codex CLI, Antigravity, and ~/.boringnotch/tokens.jsonl in C++.
/// `day_starts_31` must contain 31 local midnight epochs: [day0 ... day29, tomorrow].
void token_scanner_scan(
    const char *home_dir,
    int64_t now_epoch,
    int64_t start_today_epoch,
    int64_t start_7d_epoch,
    const int64_t *day_starts_31,
    CTokenScanResult *out_result
);

#ifdef __cplusplus
}
#endif

#endif /* TOKEN_SCANNER_H */
