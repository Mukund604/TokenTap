#include "TokenScanner.h"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <dirent.h>
#include <mutex>
#include <string>
#include <string_view>
#include <sys/stat.h>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace {

enum class Provider : uint8_t {
    Claude = 0,
    Codex = 1,
    Antigravity = 2,
    Custom = 3
};

enum class ModelKind : uint8_t {
    ClaudeOpus = 0,
    ClaudeOpusLegacy = 1,
    ClaudeSonnet = 2,
    ClaudeHaiku = 3,
    GeminiPro = 4,
    GeminiFlash = 5,
    OpenAIO3 = 6,
    OpenAIGPT4o = 7,
    OpenAIMini = 8,
    DeepSeek = 9,
    Custom = 10,
    Count = 11
};

struct TokenEvent {
    int64_t timestamp = 0;
    Provider provider = Provider::Claude;
    int64_t input = 0;
    int64_t output = 0;
    int64_t cache_create = 0;
    int64_t cache_read = 0;
    double model_mult = 1.0;
    ModelKind model_kind = ModelKind::ClaudeSonnet;
    double cost_usd = 0.0;
    std::string model_label;

    int64_t total() const { return input + output + cache_create + cache_read; }
    int64_t active_total() const { return input + output + cache_create; }
    int64_t weighted() const {
        double raw = static_cast<double>(input)
            + static_cast<double>(output) * 3.0
            + static_cast<double>(cache_create) * 1.25
            + static_cast<double>(cache_read) * 0.1;
        return static_cast<int64_t>(std::llround(raw * model_mult));
    }
};

struct FileCursor {
    int64_t mtime_sec = 0;
    long mtime_nsec = 0;
    off_t offset = 0;
    uint64_t line_counter = 0;
};

struct ModelRates {
    double input_per_m = 2.0;
    double output_per_m = 8.0;
    double cache_create_per_m = 2.0;
    double cache_read_per_m = 0.50;
};

constexpr ModelRates kDefaultRates[static_cast<size_t>(ModelKind::Count)] = {
    {5.0,  25.0,  6.25,  0.50},   // ClaudeOpus (4.5 / 5.x)
    {15.0, 75.0,  18.75, 1.50},   // ClaudeOpusLegacy (4.0 / 4.1)
    {3.0,  15.0,  3.75,  0.30},   // ClaudeSonnet
    {0.80, 4.0,   1.00,  0.08},   // ClaudeHaiku
    {1.25, 10.0,  1.25,  0.31},   // GeminiPro
    {0.15, 0.60,  0.15,  0.0375}, // GeminiFlash
    {2.0,  8.0,   2.0,   0.50},   // OpenAIO3
    {2.50, 10.0,  2.50,  1.25},   // OpenAIGPT4o
    {0.15, 0.60,  0.15,  0.075},  // OpenAIMini
    {0.27, 1.10,  0.27,  0.07},   // DeepSeek
    {2.0,  8.0,   2.0,   0.50}    // Custom
};

struct ScannerState {
    std::mutex mu;
    std::unordered_map<std::string, FileCursor> cursors;
    std::unordered_map<std::string, TokenEvent> deduped;
    std::vector<int64_t> rate_limit_epochs;
    ModelRates active_rates[static_cast<size_t>(ModelKind::Count)] = {
        kDefaultRates[0], kDefaultRates[1], kDefaultRates[2], kDefaultRates[3],
        kDefaultRates[4], kDefaultRates[5], kDefaultRates[6], kDefaultRates[7],
        kDefaultRates[8], kDefaultRates[9], kDefaultRates[10]
    };
};

ScannerState &state() {
    static ScannerState s;
    return s;
}

// Fast ISO-8601 UTC timestamp parser: "YYYY-MM-DDTHH:MM:SS(.fff)?Z"
int64_t parse_iso8601(std::string_view sv) {
    if (sv.size() < 19) return 0;
    auto dig2 = [&](size_t pos) -> int {
        if (pos + 1 >= sv.size()) return -1;
        unsigned char a = static_cast<unsigned char>(sv[pos]);
        unsigned char b = static_cast<unsigned char>(sv[pos + 1]);
        if (!std::isdigit(a) || !std::isdigit(b)) return -1;
        return (a - '0') * 10 + (b - '0');
    };
    auto dig4 = [&](size_t pos) -> int {
        int hi = dig2(pos);
        int lo = dig2(pos + 2);
        return (hi < 0 || lo < 0) ? -1 : hi * 100 + lo;
    };

    int year = dig4(0);
    int mon = dig2(5);
    int day = dig2(8);
    int hour = dig2(11);
    int min = dig2(14);
    int sec = dig2(17);
    if (year < 1970 || mon < 1 || mon > 12 || day < 1 || day > 31 ||
        hour < 0 || min < 0 || sec < 0) {
        return 0;
    }

    std::tm tm{};
    tm.tm_year = year - 1900;
    tm.tm_mon = mon - 1;
    tm.tm_mday = day;
    tm.tm_hour = hour;
    tm.tm_min = min;
    tm.tm_sec = sec;
    return static_cast<int64_t>(timegm(&tm));
}

bool extract_int_field(std::string_view line, std::string_view key, int64_t &out_val) {
    size_t pos = 0;
    while (true) {
        pos = line.find(key, pos);
        if (pos == std::string_view::npos) return false;
        size_t after = pos + key.size();
        while (after < line.size() && (line[after] == ' ' || line[after] == '\t')) {
            ++after;
        }
        if (after < line.size() && line[after] == ':') {
            ++after;
            while (after < line.size() && (line[after] == ' ' || line[after] == '\t')) {
                ++after;
            }
            if (after < line.size() && std::isdigit(static_cast<unsigned char>(line[after]))) {
                int64_t val = 0;
                while (after < line.size() && std::isdigit(static_cast<unsigned char>(line[after]))) {
                    val = val * 10 + (line[after] - '0');
                    ++after;
                }
                out_val = val;
                return true;
            }
        }
        pos = after;
    }
}

bool extract_string_field(std::string_view line, std::string_view key, std::string_view &out_val) {
    size_t pos = 0;
    while (true) {
        pos = line.find(key, pos);
        if (pos == std::string_view::npos) return false;
        size_t after = pos + key.size();
        while (after < line.size() && (line[after] == ' ' || line[after] == '\t')) {
            ++after;
        }
        if (after < line.size() && line[after] == ':') {
            ++after;
            while (after < line.size() && (line[after] == ' ' || line[after] == '\t')) {
                ++after;
            }
            if (after < line.size() && line[after] == '"') {
                size_t start = after + 1;
                size_t end = line.find('"', start);
                if (end != std::string_view::npos) {
                    out_val = line.substr(start, end - start);
                    return true;
                }
            }
        }
        pos = after;
    }
}

static bool contains_ci(std::string_view hay, std::string_view needle) {
    if (needle.size() > hay.size()) return false;
    for (size_t i = 0; i <= hay.size() - needle.size(); ++i) {
        bool ok = true;
        for (size_t j = 0; j < needle.size(); ++j) {
            char a = hay[i + j];
            char b = needle[j];
            if (a >= 'A' && a <= 'Z') a += ('a' - 'A');
            if (b >= 'A' && b <= 'Z') b += ('a' - 'A');
            if (a != b) { ok = false; break; }
        }
        if (ok) return true;
    }
    return false;
}

ModelKind classify_model(std::string_view model, Provider provider) {
    if (contains_ci(model, "opus")) {
        if (contains_ci(model, "opus-4-0") || contains_ci(model, "opus-4-1")) {
            return ModelKind::ClaudeOpusLegacy;
        }
        return ModelKind::ClaudeOpus;
    }
    if (contains_ci(model, "haiku")) return ModelKind::ClaudeHaiku;
    if (contains_ci(model, "sonnet") || contains_ci(model, "claude")) return ModelKind::ClaudeSonnet;
    if (contains_ci(model, "flash")) return ModelKind::GeminiFlash;
    if (contains_ci(model, "gemini") || contains_ci(model, "antigravity")) return ModelKind::GeminiPro;
    if (contains_ci(model, "deepseek")) return ModelKind::DeepSeek;
    if (contains_ci(model, "mini") || contains_ci(model, "nano")) return ModelKind::OpenAIMini;
    if (contains_ci(model, "gpt-4o")) return ModelKind::OpenAIGPT4o;
    if (contains_ci(model, "o3") || contains_ci(model, "o4") || contains_ci(model, "o1") ||
        contains_ci(model, "gpt-5") || contains_ci(model, "codex")) {
        return ModelKind::OpenAIO3;
    }
    switch (provider) {
        case Provider::Claude: return ModelKind::ClaudeSonnet;
        case Provider::Codex: return ModelKind::OpenAIO3;
        case Provider::Antigravity: return ModelKind::GeminiPro;
        case Provider::Custom: return ModelKind::Custom;
    }
    return ModelKind::Custom;
}

const char *model_display_name(ModelKind kind);

std::string format_model_label(std::string_view raw, ModelKind kind) {
    if (raw == "<synthetic>") {
        return "";
    }
    if (raw.empty()) {
        return model_display_name(kind);
    }
    // Strip provider prefix like "anthropic/" or "google/"
    if (auto slash = raw.rfind('/'); slash != std::string_view::npos) {
        raw = raw.substr(slash + 1);
    }
    if (contains_ci(raw, "claude-")) {
        // e.g. claude-opus-5-5, claude-sonnet-5-5-medium, claude-haiku-3-5
        std::string family = contains_ci(raw, "opus") ? "Opus"
            : contains_ci(raw, "sonnet") ? "Sonnet"
            : contains_ci(raw, "haiku") ? "Haiku" : "Claude";
        // Extract first two numeric version tokens if present (e.g. 5-5 -> 5.5)
        std::string ver;
        for (size_t i = 0; i < raw.size(); ++i) {
            if (raw[i] >= '0' && raw[i] <= '9') {
                if (!ver.empty() && ver.back() != '.') ver.push_back('.');
                while (i < raw.size() && raw[i] >= '0' && raw[i] <= '9') {
                    ver.push_back(raw[i++]);
                }
                if (ver.find('.') != std::string::npos) break;
            }
        }
        return ver.empty() ? family : (family + " " + ver);
    }
    if (contains_ci(raw, "gemini-")) {
        // e.g. gemini-4-hydrogen-high -> Gemini 4 Hydrogen
        std::string out = "Gemini";
        size_t pos = 7;
        int parts = 0;
        while (pos < raw.size() && parts < 2) {
            size_t dash = raw.find('-', pos);
            std::string_view tok = (dash == std::string_view::npos) ? raw.substr(pos) : raw.substr(pos, dash - pos);
            if (!tok.empty() && tok != "high" && tok != "medium" && tok != "low" && tok != "tiered") {
                out.push_back(' ');
                char first = tok[0];
                if (first >= 'a' && first <= 'z') first -= ('a' - 'A');
                out.push_back(first);
                out.append(tok.substr(1));
                ++parts;
            }
            if (dash == std::string_view::npos) break;
            pos = dash + 1;
        }
        return out;
    }
    if (raw.size() <= 28) return std::string(raw);
    return model_display_name(kind);
}

const char *model_display_name(ModelKind kind) {
    switch (kind) {
        case ModelKind::ClaudeOpus: return "Opus 5.5";
        case ModelKind::ClaudeOpusLegacy: return "Opus 4";
        case ModelKind::ClaudeSonnet: return "Sonnet 4";
        case ModelKind::ClaudeHaiku: return "Haiku";
        case ModelKind::GeminiPro: return "Gemini Pro";
        case ModelKind::GeminiFlash: return "Gemini Flash";
        case ModelKind::OpenAIO3: return "o3 / Codex";
        case ModelKind::OpenAIGPT4o: return "GPT-4o";
        case ModelKind::OpenAIMini: return "GPT-4o mini";
        case ModelKind::DeepSeek: return "DeepSeek";
        default: return "AI";
    }
}

inline double compute_event_cost_usd(
    const ModelRates *rates_table,
    ModelKind kind,
    int64_t input,
    int64_t output,
    int64_t cache_create,
    int64_t cache_read
) {
    constexpr double kInvM = 1.0 / 1000000.0;
    size_t idx = static_cast<size_t>(kind);
    if (idx >= static_cast<size_t>(ModelKind::Count)) idx = static_cast<size_t>(ModelKind::Custom);
    const ModelRates &r = rates_table[idx];
    return (static_cast<double>(input) * r.input_per_m
          + static_cast<double>(output) * r.output_per_m
          + static_cast<double>(cache_create) * r.cache_create_per_m
          + static_cast<double>(cache_read) * r.cache_read_per_m) * kInvM;
}

double model_multiplier(std::string_view model) {
    if (model.find("opus") != std::string_view::npos || model.find("Opus") != std::string_view::npos) {
        return 3.0;
    }
    if (model.find("haiku") != std::string_view::npos || model.find("Haiku") != std::string_view::npos) {
        return 0.35;
    }
    return 1.0;
}

void collect_files(
    const std::string &dir_path,
    Provider provider,
    int64_t cutoff_epoch,
    bool skip_hidden,
    const char *exact_filename,
    std::vector<std::pair<std::string, Provider>> &out
) {
    DIR *dir = opendir(dir_path.c_str());
    if (!dir) return;

    struct dirent *entry = nullptr;
    while ((entry = readdir(dir)) != nullptr) {
        const char *name = entry->d_name;
        if (name[0] == '.' && (name[1] == '\0' || (name[1] == '.' && name[2] == '\0'))) {
            continue;
        }
        if (skip_hidden && name[0] == '.') {
            continue;
        }
        std::string full = dir_path + "/" + name;
        struct stat st{};
        if (stat(full.c_str(), &st) != 0) continue;

        if (S_ISDIR(st.st_mode)) {
            collect_files(full, provider, cutoff_epoch, skip_hidden, exact_filename, out);
        } else if (S_ISREG(st.st_mode)) {
            if (st.st_mtime < cutoff_epoch) continue;
            size_t len = std::strlen(name);
            if (exact_filename != nullptr) {
                if (std::strcmp(name, exact_filename) == 0) {
                    out.emplace_back(std::move(full), provider);
                }
            } else if (len > 6 && std::strcmp(name + len - 6, ".jsonl") == 0) {
                out.emplace_back(std::move(full), provider);
            }
        }
    }
    closedir(dir);
}

std::string basename_of(const std::string &path) {
    size_t slash = path.find_last_of('/');
    return slash == std::string::npos ? path : path.substr(slash + 1);
}

std::string agy_convo_id(const std::string &path) {
    // .../<convoID>/.system_generated/logs/transcript.jsonl
    size_t marker = path.find("/.system_generated/");
    if (marker == std::string::npos) return basename_of(path);
    size_t prev_slash = path.find_last_of('/', marker - 1);
    if (prev_slash == std::string::npos) return path.substr(0, marker);
    return path.substr(prev_slash + 1, marker - prev_slash - 1);
}

void parse_line(
    std::string_view line,
    Provider provider,
    const std::string &file_path,
    uint64_t line_idx,
    int64_t fallback_mtime,
    ScannerState &st
) {
    if (line.empty()) return;

    if (provider == Provider::Claude) {
        if (line.find("\"error\"") != std::string_view::npos &&
            (line.find("rate") != std::string_view::npos || line.find("429") != std::string_view::npos)) {
            std::string_view ts_sv;
            int64_t ts = extract_string_field(line, "\"timestamp\"", ts_sv) ? parse_iso8601(ts_sv) : 0;
            st.rate_limit_epochs.push_back(ts > 0 ? ts : fallback_mtime);
        }
        size_t usage_pos = line.find("\"usage\"");
        if (usage_pos == std::string_view::npos) return;
        if (line.find("<synthetic>") != std::string_view::npos) return;

        std::string_view usage_sv = line.substr(usage_pos);
        size_t iter_pos = usage_sv.find("\"iterations\"");
        if (iter_pos != std::string_view::npos) {
            usage_sv = usage_sv.substr(0, iter_pos);
        }

        int64_t input = 0, output = 0, cache_create = 0, cache_read = 0;
        extract_int_field(usage_sv, "\"input_tokens\"", input);
        extract_int_field(usage_sv, "\"output_tokens\"", output);
        extract_int_field(usage_sv, "\"cache_creation_input_tokens\"", cache_create);
        extract_int_field(usage_sv, "\"cache_read_input_tokens\"", cache_read);
        if (input + output + cache_create + cache_read <= 0) return;

        std::string_view ts_sv;
        int64_t ts = extract_string_field(line, "\"timestamp\"", ts_sv) ? parse_iso8601(ts_sv) : 0;
        if (ts <= 0) ts = fallback_mtime;

        std::string_view model_sv = "claude";
        extract_string_field(line, "\"model\"", model_sv);

        std::string_view req_sv;
        std::string key = "claude:";
        if (extract_string_field(line, "\"requestId\"", req_sv)) {
            key.append(req_sv);
        } else if (extract_string_field(line, "\"id\"", req_sv)) {
            key.append(req_sv);
        } else {
            key.append(basename_of(file_path));
            key.push_back('#');
            key.append(std::to_string(line_idx));
        }

        ModelKind mk = classify_model(model_sv, Provider::Claude);
        TokenEvent ev{ts, Provider::Claude, input, output, cache_create, cache_read, model_multiplier(model_sv), mk, 0.0, format_model_label(model_sv, mk)};
        auto it = st.deduped.find(key);
        if (it == st.deduped.end() || ev.total() > it->second.total()) {
            st.deduped[std::move(key)] = ev;
        }
    } else if (provider == Provider::Codex) {
        if (line.find("\"token_count\"") == std::string_view::npos) return;
        size_t ltu_pos = line.find("\"last_token_usage\"");
        if (ltu_pos == std::string_view::npos) return;

        std::string_view sub = line.substr(ltu_pos);
        int64_t raw_input = 0, output = 0, cached = 0;
        extract_int_field(sub, "\"input_tokens\"", raw_input);
        extract_int_field(sub, "\"output_tokens\"", output);
        extract_int_field(sub, "\"cached_input_tokens\"", cached);
        int64_t uncached = std::max<int64_t>(0, raw_input - cached);
        if (uncached + output + cached <= 0) return;

        std::string_view ts_sv;
        int64_t ts = extract_string_field(line, "\"timestamp\"", ts_sv) ? parse_iso8601(ts_sv) : 0;
        if (ts <= 0) ts = fallback_mtime;

        std::string_view model_sv = "codex";
        extract_string_field(line, "\"model\"", model_sv);
        ModelKind mk = classify_model(model_sv, Provider::Codex);

        std::string key = "codex:" + basename_of(file_path) + "#" + std::to_string(line_idx);
        st.deduped[std::move(key)] = TokenEvent{ts, Provider::Codex, uncached, output, 0, cached, 1.0, mk, 0.0, format_model_label(model_sv, mk)};
    } else if (provider == Provider::Antigravity) {
        // Antigravity transcript.jsonl
        if (line.find("\"input_tokens\"") == std::string_view::npos &&
            line.find("\"output_tokens\"") == std::string_view::npos) {
            return;
        }
        int64_t input = 0, output = 0, cache_read = 0, step_idx = static_cast<int64_t>(line_idx);
        extract_int_field(line, "\"input_tokens\"", input);
        extract_int_field(line, "\"output_tokens\"", output);
        extract_int_field(line, "\"cache_read_tokens\"", cache_read);
        if (input + output + cache_read <= 0) return;
        extract_int_field(line, "\"step_index\"", step_idx);

        std::string_view ts_sv;
        int64_t ts = extract_string_field(line, "\"created_at\"", ts_sv) ? parse_iso8601(ts_sv) : 0;
        if (ts <= 0) ts = fallback_mtime;

        std::string_view model_sv = "gemini";
        extract_string_field(line, "\"model\"", model_sv);

        ModelKind mk = classify_model(model_sv, Provider::Antigravity);
        std::string key = "agy:" + agy_convo_id(file_path) + ":" + std::to_string(step_idx);
        TokenEvent ev{ts, Provider::Antigravity, input, output, 0, cache_read, model_multiplier(model_sv), mk, 0.0, format_model_label(model_sv, mk)};
        auto it = st.deduped.find(key);
        if (it == st.deduped.end() || ev.total() > it->second.total()) {
            st.deduped[std::move(key)] = ev;
        }
    } else {
        // Custom ~/.boringnotch/tokens.jsonl (supports OpenAI/OpenRouter or Anthropic field names)
        int64_t input = 0, output = 0, cache_read = 0;
        if (!extract_int_field(line, "\"input_tokens\"", input)) {
            extract_int_field(line, "\"prompt_tokens\"", input);
        }
        if (!extract_int_field(line, "\"output_tokens\"", output)) {
            extract_int_field(line, "\"completion_tokens\"", output);
        }
        extract_int_field(line, "\"cache_read_tokens\"", cache_read);
        if (input + output + cache_read <= 0) return;

        std::string_view ts_sv;
        int64_t ts = (extract_string_field(line, "\"timestamp\"", ts_sv) || extract_string_field(line, "\"created_at\"", ts_sv))
            ? parse_iso8601(ts_sv) : 0;
        if (ts <= 0) ts = fallback_mtime;

        std::string_view model_sv = "custom";
        extract_string_field(line, "\"model\"", model_sv);

        ModelKind mk = classify_model(model_sv, Provider::Custom);
        std::string key = "custom:" + basename_of(file_path) + "#" + std::to_string(line_idx);
        st.deduped[std::move(key)] = TokenEvent{ts, Provider::Custom, input, output, 0, cache_read, model_multiplier(model_sv), mk, 0.0, format_model_label(model_sv, mk)};
    }
}

} // namespace

extern "C" void token_scanner_set_rates(const CModelRateOverride *rates, int32_t count) {
    ScannerState &st = state();
    std::lock_guard<std::mutex> lock(st.mu);
    for (size_t i = 0; i < static_cast<size_t>(ModelKind::Count); ++i) {
        st.active_rates[i] = kDefaultRates[i];
    }
    if (!rates || count <= 0) return;
    for (int32_t i = 0; i < count; ++i) {
        int32_t mk = rates[i].model_kind;
        if (mk >= 0 && mk < static_cast<int32_t>(ModelKind::Count) &&
            (rates[i].input_per_m > 0 || rates[i].output_per_m > 0)) {
            st.active_rates[mk] = ModelRates{
                rates[i].input_per_m,
                rates[i].output_per_m,
                rates[i].cache_create_per_m,
                rates[i].cache_read_per_m
            };
        }
    }
}

extern "C" void token_scanner_scan(
    const char *home_dir,
    int64_t now_epoch,
    int64_t start_today_epoch,
    int64_t start_7d_epoch,
    const int64_t *day_starts_31,
    CTokenScanResult *out_result
) {
    if (!home_dir || !day_starts_31 || !out_result) return;
    std::memset(out_result, 0, sizeof(CTokenScanResult));

    std::string home(home_dir);
    int64_t cutoff_32d = now_epoch - 32LL * 86400LL;
    int64_t start_30d_epoch = day_starts_31[0];

    std::vector<std::pair<std::string, Provider>> files;
    files.reserve(256);
    collect_files(home + "/.claude/projects", Provider::Claude, cutoff_32d, true, nullptr, files);
    collect_files(home + "/.codex/sessions", Provider::Codex, cutoff_32d, true, nullptr, files);
    collect_files(home + "/.gemini/antigravity/brain", Provider::Antigravity, cutoff_32d, false, "transcript.jsonl", files);
    collect_files(home + "/.boringnotch", Provider::Custom, cutoff_32d, true, nullptr, files);

    ScannerState &st = state();
    std::lock_guard<std::mutex> lock(st.mu);

    char *line_buf = nullptr;
    size_t line_cap = 0;

    for (const auto &[path, provider] : files) {
        struct stat file_st{};
        if (stat(path.c_str(), &file_st) != 0) continue;

        int64_t msec = static_cast<int64_t>(file_st.st_mtimespec.tv_sec);
        long mnsec = file_st.st_mtimespec.tv_nsec;
        off_t fsize = file_st.st_size;

        FileCursor &cur = st.cursors[path];
        if (cur.mtime_sec == msec && cur.mtime_nsec == mnsec && cur.offset == fsize) {
            continue; // Unchanged — 0 bytes read
        }
        if (fsize < cur.offset) {
            cur.offset = 0;
            cur.line_counter = 0;
        }

        FILE *fp = std::fopen(path.c_str(), "rb");
        if (!fp) continue;
        if (cur.offset > 0) {
            fseeko(fp, cur.offset, SEEK_SET);
        }

        off_t safe_offset = cur.offset;
        ssize_t nread = 0;
        while ((nread = getline(&line_buf, &line_cap, fp)) != -1) {
            // Do not advance past a partial line that hasn't flushed its trailing newline yet
            if (nread == 0 || line_buf[nread - 1] != '\n') {
                break;
            }
            while (nread > 0 && (line_buf[nread - 1] == '\n' || line_buf[nread - 1] == '\r')) {
                --nread;
            }
            parse_line(std::string_view(line_buf, static_cast<size_t>(nread)), provider, path, cur.line_counter++, msec, st);
            safe_offset = ftello(fp);
        }

        cur.offset = safe_offset;
        cur.mtime_sec = msec;
        cur.mtime_nsec = mnsec;
        std::fclose(fp);
    }

    if (line_buf) {
        std::free(line_buf);
    }

    for (int i = 0; i < 30; ++i) {
        out_result->series30[i].day_start_epoch = day_starts_31[i];
    }

    int64_t five_hours_ago = now_epoch - 5LL * 3600LL;
    int64_t today_input_pool = 0;
    int64_t today_cache_read = 0;
    std::unordered_set<int64_t> active_day_indices;
    int64_t latest_model_ts = 0;
    std::string latest_model_label;

    for (const auto &[key, ev] : st.deduped) {
        (void)key;
        int64_t tot = ev.total();
        int64_t act = ev.active_total();
        double ev_cost = compute_event_cost_usd(st.active_rates, ev.model_kind, ev.input, ev.output, ev.cache_create, ev.cache_read);
        size_t mk_idx = static_cast<size_t>(ev.model_kind);
        (void)mk_idx;
        if (tot > 0 && !ev.model_label.empty() && ev.timestamp >= latest_model_ts) {
            latest_model_ts = ev.timestamp;
            latest_model_label = ev.model_label;
        }

        if (tot > 0 && ev.timestamp >= start_30d_epoch && ev.timestamp < day_starts_31[30]) {
            const int64_t *it = std::upper_bound(day_starts_31, day_starts_31 + 31, ev.timestamp);
            int day_idx = static_cast<int>(it - day_starts_31) - 1;
            if (day_idx >= 0 && day_idx < 30) {
                active_day_indices.insert(day_idx);
                auto &b = out_result->series30[day_idx];
                b.total += tot;
                b.active_total += act;
                b.cost_usd += ev_cost;
                if (ev.provider == Provider::Claude) b.claude += tot;
                else if (ev.provider == Provider::Codex) b.codex += tot;
                else if (ev.provider == Provider::Antigravity) b.antigravity += tot;
            }
            out_result->month_tokens += tot;
            out_result->month_active_tokens += act;
            out_result->month_cost_usd += ev_cost;
        }

        if (ev.timestamp >= start_7d_epoch) {
            out_result->week_tokens += tot;
            out_result->week_active_tokens += act;
            out_result->week_cost_usd += ev_cost;
        }

        if (ev.timestamp >= start_today_epoch) {
            out_result->today_tokens += tot;
            out_result->today_active_tokens += act;
            out_result->today_cost_usd += ev_cost;
            if (ev.provider == Provider::Claude) out_result->today_claude += tot;
            else if (ev.provider == Provider::Codex) out_result->today_codex += tot;
            else out_result->today_antigravity += tot;
            today_input_pool += ev.input + ev.cache_create + ev.cache_read;
            today_cache_read += ev.cache_read;
        }

        if (ev.timestamp >= five_hours_ago && ev.timestamp <= now_epoch) {
            out_result->five_hour_tokens += tot;
            out_result->five_hour_weighted += ev.weighted();
            if (out_result->earliest_five_hour_epoch == 0 || ev.timestamp < out_result->earliest_five_hour_epoch) {
                out_result->earliest_five_hour_epoch = ev.timestamp;
            }
        }
    }

    if (today_input_pool > 0) {
        out_result->today_cache_hit_percent = static_cast<int32_t>(
            std::llround(static_cast<double>(today_cache_read) / static_cast<double>(today_input_pool) * 100.0)
        );
    }

    // Streak ending today (idx 29) or yesterday (idx 28)
    int64_t cursor = active_day_indices.count(29) ? 29 : 28;
    int32_t streak = 0;
    while (cursor >= 0 && active_day_indices.count(cursor)) {
        ++streak;
        --cursor;
    }
    out_result->streak_days = streak;
    out_result->scanned_file_count = static_cast<int32_t>(files.size());

    // Use most recently active model label
    std::snprintf(out_result->top_model, sizeof(out_result->top_model), "%s", latest_model_label.c_str());

    if (!st.rate_limit_epochs.empty()) {
        int64_t latest = *std::max_element(st.rate_limit_epochs.begin(), st.rate_limit_epochs.end());
        int64_t win_start = latest - 5LL * 3600LL;
        int64_t sum_at_limit = 0;
        for (const auto &[key, ev] : st.deduped) {
            (void)key;
            if (ev.timestamp >= win_start && ev.timestamp <= latest) {
                sum_at_limit += ev.weighted();
            }
        }
        if (sum_at_limit > 50000) {
            out_result->learned_five_hour_limit = sum_at_limit;
        }
    }
}
