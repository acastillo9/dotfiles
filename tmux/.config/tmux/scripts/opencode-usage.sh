#!/usr/bin/env bash
#
# opencode-usage.sh — fetch OpenCode Go usage limits from the console API
# and extract the 5-hour, weekly, and monthly usage values.
#
# Data source: https://opencode.ai/console/api/go/status
# (the numbers behind the "Usage limits" card on
#  https://opencode.ai/console/<workspace>/go)
#
# The workspace defaults to wrk_01KXS4TGQV5DP8YRTAM8TQWY5X, matching the
# console URL. Override with --workspace-id or $OPENCODE_WORKSPACE_ID.
#
# Authentication is NOT hardcoded. It is read from, in order:
#   1. $OPENCODE_COOKIE                      (raw Cookie header value)
#   2. the file given with --cookie-file
#   3. $OPENCODE_COOKIE_FILE
#   4. ~/.config/opencode-usage/cookie       (default)
# If no cookie is available, an API key is used instead from:
#   1. $OPENCODE_API_KEY
#   2. the file given with --api-key-file
#   3. $OPENCODE_API_KEY_FILE
#   4. ~/.config/opencode-usage/api-key      (default)
#
# The cookie file must contain the raw Cookie header value from a signed-in
# opencode.ai browser session, e.g.
#   __Host-console_session=...; auth=...
# The API key file must contain a single OpenCode API key (sk-... / oc_sk_...).
#
# Usage:
#   ./opencode-usage.sh                 # human readable
#   ./opencode-usage.sh -o json         # JSON
#   ./opencode-usage.sh -o percent      # highest of the three windows, e.g. 41
#   ./opencode-usage.sh -o bar          # bars + percentages + reset countdowns
#   ./opencode-usage.sh -o tmux         # styled one-liner for the tmux status bar
#   ./opencode-usage.sh --cache 300     # serve a cached result for up to 5 min
#   ./opencode-usage.sh --refresh       # ignore the cache and re-fetch
#   ./opencode-usage.sh --json-file /tmp/status.json   # parse a saved response
#   ./opencode-usage.sh --save-json /tmp/status.json   # dump the raw response

set -uo pipefail

URL="https://opencode.ai/console/api/go/status"
WORKSPACE_ID="${OPENCODE_WORKSPACE_ID:-wrk_01KXS4TGQV5DP8YRTAM8TQWY5X}"
DEFAULT_COOKIE_FILE="${HOME}/.config/opencode-usage/cookie"
DEFAULT_API_KEY_FILE="${HOME}/.config/opencode-usage/api-key"
FORMAT="text"
SAVE_JSON=""
JSON_FILE=""
COOKIE_FILE="${OPENCODE_COOKIE_FILE:-$DEFAULT_COOKIE_FILE}"
API_KEY_FILE="${OPENCODE_API_KEY_FILE:-$DEFAULT_API_KEY_FILE}"

CACHE_TTL=0
CACHE_FILE=""
REFRESH=0
BAR_WIDTH=""
WARN=70
CRIT=95
LOCK_STALE=90
_OC_FETCH_TMP=""
_OC_ERR_TMP=""

die() { printf '%s: %s\n' "${0##*/}" "$*" >&2; exit 1; }

need_arg() { [ "$#" -ge 2 ] || die "option $1 requires an argument"; }

usage() {
  awk 'NR > 1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    -o|--output)      need_arg "$@"; FORMAT="$2"; shift 2 ;;
    --cookie-file)    need_arg "$@"; COOKIE_FILE="$2"; shift 2 ;;
    --api-key-file)   need_arg "$@"; API_KEY_FILE="$2"; shift 2 ;;
    --workspace-id)   need_arg "$@"; WORKSPACE_ID="$2"; shift 2 ;;
    --save-json)      need_arg "$@"; SAVE_JSON="$2"; shift 2 ;;
    --json-file)      need_arg "$@"; JSON_FILE="$2"; shift 2 ;;   # parse a local file, skip fetch
    -u|--url)         need_arg "$@"; URL="$2"; shift 2 ;;
    --cache)          need_arg "$@"; CACHE_TTL="$2"; shift 2 ;;
    --cache-file)     need_arg "$@"; CACHE_FILE="$2"; shift 2 ;;
    --refresh)        REFRESH=1; shift ;;
    --bar-width)      need_arg "$@"; BAR_WIDTH="$2"; shift 2 ;;
    --warn)           need_arg "$@"; WARN="$2"; shift 2 ;;
    --crit)           need_arg "$@"; CRIT="$2"; shift 2 ;;
    -h|--help)        usage ;;
    *)                die "unknown option: $1 (try --help)" ;;
  esac
done

case "$FORMAT" in
  text|json|percent|bar|tmux|raw) ;;
  *) die "invalid --output '$FORMAT' (text|json|percent|bar|tmux|raw)" ;;
esac

case "$CACHE_TTL" in
  ''|*[!0-9]*) die "--cache expects a whole number of seconds" ;;
esac

case "$WARN" in
  ''|*[!0-9]*) die "--warn expects a whole number" ;;
esac

case "$CRIT" in
  ''|*[!0-9]*) die "--crit expects a whole number" ;;
esac

[ -n "$CACHE_FILE" ] || CACHE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/opencode-usage/usage.tsv"
CACHE_DIR="$(dirname "$CACHE_FILE")"
LOCK_DIR="${CACHE_DIR}/.lock"

if [ -z "$BAR_WIDTH" ]; then
  if [ "$FORMAT" = "tmux" ]; then BAR_WIDTH=10; else BAR_WIDTH=30; fi
fi

case "$BAR_WIDTH" in
  ''|*[!0-9]*) die "--bar-width expects a whole number" ;;
esac

# --save-json and raw output always need a live document, never the cache.
if [ -n "$SAVE_JSON" ] || [ "$FORMAT" = "raw" ]; then CACHE_TTL=0; fi

command -v curl >/dev/null 2>&1 || die "curl not found"
command -v perl >/dev/null 2>&1 || die "perl not found"

# ---------------------------------------------------------------- fetch -----
curl_quote() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

fetch_json() {
  if [ -n "$JSON_FILE" ]; then
    [ -r "$JSON_FILE" ] || die "cannot read $JSON_FILE"
    cat "$JSON_FILE"
    return 0
  fi

  local cookie key auth_header http_code header_cfg err_detail
  cookie="${OPENCODE_COOKIE:-}"
  if [ -z "$cookie" ] && [ -r "$COOKIE_FILE" ]; then
    cookie="$(tr -d '\r\n' < "$COOKIE_FILE")"
  fi

  if [ -n "$cookie" ]; then
    auth_header="header = \"Cookie: $(curl_quote "$cookie")\""
  else
    key="${OPENCODE_API_KEY:-}"
    if [ -z "$key" ] && [ -r "$API_KEY_FILE" ]; then
      key="$(tr -d '\r\n' < "$API_KEY_FILE")"
    fi
    [ -n "$key" ] || die "no credentials: set \$OPENCODE_COOKIE or create $COOKIE_FILE (or set \$OPENCODE_API_KEY / create $API_KEY_FILE)"
    auth_header="header = \"Authorization: Bearer $(curl_quote "$key")\""
  fi

  _OC_FETCH_TMP="$(mktemp -t opencode-usage.XXXXXX)" || die "mktemp failed"
  trap 'rm -f "${_OC_FETCH_TMP:-}"' EXIT INT TERM

  # Pass credentials via stdin (-K -) so they are never exposed in `ps`.
  header_cfg="$(
    printf '%s\n' "$auth_header"
    printf 'header = "accept: application/json"\n'
    if [ -n "$WORKSPACE_ID" ]; then
      printf 'header = "x-org-id: %s"\n' "$(curl_quote "$WORKSPACE_ID")"
    fi
    printf 'header = "referer: https://opencode.ai/console/%s/go"\n' "$(curl_quote "$WORKSPACE_ID")"
    printf 'header = "user-agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36"\n'
  )"

  http_code="$(printf '%s\n' "$header_cfg" | \
    curl -sS --compressed --max-time 30 \
      -K - \
      -o "$_OC_FETCH_TMP" -w '%{http_code}' \
      --url "$URL")" \
    || die "curl request failed"

  if [ "$http_code" != "200" ]; then
    err_detail="$(perl -MJSON::PP -0777 -ne '
      my $d = eval { JSON::PP->new->utf8->decode($_) };
      exit 0 unless ref $d eq "HASH";
      my $tag = defined $d->{_tag} ? $d->{_tag} : (defined $d->{type} ? $d->{type} : "");
      my $msg = defined $d->{message} ? $d->{message} : "";
      $msg =~ s/\s+/ /g;
      my $s = join(": ", grep { length } ($tag, $msg));
      print substr($s, 0, 200);
    ' "$_OC_FETCH_TMP" 2>/dev/null)"
    die "HTTP $http_code from $URL${err_detail:+ ($err_detail)}"
  fi

  cat "$_OC_FETCH_TMP"
}

# ---------------------------------------------------------------- parse -----
# Emits one pipe-separated line:
#   used5|limit5|pct5|reset5|usedW|limitW|pctW|resetW|usedM|limitM|pctM|resetM
# resetN is a Unix epoch, or "-" when the API returns null (e.g. "Starts on
# first use" for the 5-hour window).
parse_json() {
  perl -MJSON::PP -MTime::Local=timegm -0777 -ne '
    my $data = eval { JSON::PP->new->utf8->decode($_) };
    if ($@ || ref $data ne "HASH") {
      print STDERR "invalid JSON response\n";
      exit 1;
    }

    my $access = $data->{access};
    if (ref $access ne "HASH") {
      print STDERR "no active Go subscription in response\n";
      exit 1;
    }

    my $meters = $access->{meters};
    if (ref $meters ne "HASH") {
      print STDERR "response has no access.meters\n";
      exit 1;
    }

    my @vals;
    for my $name (qw(fiveHour week month)) {
      my $m = $meters->{$name};
      if (ref $m ne "HASH") {
        print STDERR "response is missing the $name meter\n";
        exit 1;
      }

      my $used  = $m->{usedMicroCents};
      my $limit = $m->{limitMicroCents};
      if (!defined $used || !defined $limit) {
        print STDERR "meter $name is missing usage fields\n";
        exit 1;
      }

      my $us = "$used";
      my $ls = "$limit";
      $us =~ s/^\s+|\s+$//g;
      $ls =~ s/^\s+|\s+$//g;
      if ($us !~ /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/ ||
          $ls !~ /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/) {
        print STDERR "meter $name has non-numeric usage fields\n";
        exit 1;
      }

      my $used_s  = sprintf("%.0f", 0 + $us);
      my $limit_s = sprintf("%.0f", 0 + $ls);

      # Matches the console UI: BigInt used*100n/limitMicroCents (truncating),
      # clamped to 100 when the window is used up.
      my $pct;
      {
        use integer;
        my $u = 0 + $used_s;
        my $l = 0 + $limit_s;
        $pct = ($l <= 0 || $u >= $l) ? 100 : int(($u * 100) / $l);
      }

      my $epoch = "-";
      my $r = $m->{resetsAt};
      if (defined $r && !ref($r) && length "$r") {
        if ($r =~ /^\d{10,}$/) {
          $epoch = length($r) >= 13 ? int($r / 1000) : int($r);
        } elsif ($r =~ /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?)?(?:Z|([+-])(\d{2}):?(\d{2}))?$/) {
          my ($y, $mo, $d, $h, $mi, $s, $sign, $oh, $om) =
            ($1, $2, $3, $4 // 0, $5 // 0, $6 // 0, $7, $8 // 0, $9 // 0);
          my $t = eval { timegm($s, $mi, $h, $d, $mo - 1, $y - 1900) };
          if (defined $t) {
            my $off = $oh * 3600 + $om * 60;
            $t -= $off if $sign eq "+";
            $t += $off if $sign eq "-";
            $epoch = $t;
          }
        }
      }

      push @vals, ($used_s, $limit_s, $pct, $epoch);
    }

    print join("|", @vals), "\n";
  '
}

fetch_and_parse() {
  local raw parsed
  raw="$(fetch_json)" || return 1

  if [ -n "$SAVE_JSON" ]; then printf '%s\n' "$raw" > "$SAVE_JSON" || die "could not write $SAVE_JSON"; fi

  case "$raw" in
    '<!DOCTYPE'*|'<html'*|*'<html'*)
      die "got HTML instead of JSON (session cookie/API key invalid or expired?)" ;;
  esac

  parsed="$(printf '%s' "$raw" | parse_json)" || return 1
  [ -n "$parsed" ] || die "could not find usage limits in the response (layout changed? try --save-json)"
  printf '%s\n' "$parsed"
}

# ---------------------------------------------------------------- cache -----
file_mtime() { stat -f %m "$1" 2>/dev/null || stat -c %Y "$1" 2>/dev/null; }

cache_is_fresh() {
  local mtime now
  [ -s "$CACHE_FILE" ] || return 1
  mtime="$(file_mtime "$CACHE_FILE")"
  [ -n "$mtime" ] || return 1
  now="$(date +%s)"
  [ "$((now - mtime))" -lt "$CACHE_TTL" ]
}

cache_write() {
  local tmp="${CACHE_FILE}.$$"
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
  printf '%s\n' "$1" > "$tmp" 2>/dev/null || return 1
  mv -f "$tmp" "$CACHE_FILE" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

lock_acquire() {
  local mtime now
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
  mkdir "$LOCK_DIR" 2>/dev/null && return 0
  # Reap a lock left behind by a process that died mid-fetch.
  mtime="$(file_mtime "$LOCK_DIR")"
  if [ -n "$mtime" ]; then
    now="$(date +%s)"
    if [ "$((now - mtime))" -ge "$LOCK_STALE" ]; then
      rmdir "$LOCK_DIR" 2>/dev/null
      mkdir "$LOCK_DIR" 2>/dev/null && return 0
    fi
  fi
  return 1
}

# get_data emits a leading "stale" flag followed by the pipe-separated fields,
# so the caller can tell whether the numbers came from a failed refresh.
get_data() {
  local parsed

  # Local JSON, or caching switched off: original behaviour.
  # --refresh still populates the cache even without --cache, otherwise a forced
  # refresh would fetch and then throw the result away, leaving the status bar
  # on its old value until the TTL lapsed on its own.
  if [ -n "$JSON_FILE" ] || { [ "$CACHE_TTL" -eq 0 ] && [ "$REFRESH" -eq 0 ]; }; then
    parsed="$(fetch_and_parse)" || return 1
    printf '0|%s\n' "$parsed"
    return 0
  fi

  if [ "$REFRESH" -eq 0 ] && cache_is_fresh; then
    printf '0|%s\n' "$(cat "$CACHE_FILE")"
    return 0
  fi

  if lock_acquire; then
    _OC_ERR_TMP="$(mktemp -t opencode-usage-err.XXXXXX)" || _OC_ERR_TMP=""
    trap 'rmdir "$LOCK_DIR" 2>/dev/null || true; [ -n "${_OC_ERR_TMP:-}" ] && rm -f "$_OC_ERR_TMP"' EXIT INT TERM

    if parsed="$(fetch_and_parse 2>"${_OC_ERR_TMP:-/dev/null}")" && [ -n "$parsed" ]; then
      cache_write "$parsed"
      printf '0|%s\n' "$parsed"
      return 0
    fi
    # Refresh failed: fall back to whatever we last knew.
    if [ -s "$CACHE_FILE" ]; then
      printf '1|%s\n' "$(cat "$CACHE_FILE")"
      return 0
    fi
    # Nothing cached at all — replay the captured error without re-fetching.
    [ -n "${_OC_ERR_TMP:-}" ] && [ -s "$_OC_ERR_TMP" ] && cat "$_OC_ERR_TMP" >&2
    return 1
  fi

  # Another process holds the lock and is fetching right now.
  if [ -s "$CACHE_FILE" ]; then
    printf '1|%s\n' "$(cat "$CACHE_FILE")"
    return 0
  fi
  return 1
}

# --------------------------------------------------------------- colors -----
# Read the live catppuccin palette from tmux; fall back to mocha literals.
thm() {
  local v=""
  if command -v tmux >/dev/null 2>&1; then
    v="$(tmux show -gqv "$1" 2>/dev/null)"
  fi
  [ -n "$v" ] || v="$2"
  printf '%s' "$v"
}

# --------------------------------------------------------------- output -----
fmt_reset() {
  local epoch="$1" now diff mins hours days rem
  [ "$epoch" = "-" ] && return 0
  now="${NOW:-$(date +%s)}"
  diff=$((epoch - now))
  if [ "$diff" -le 0 ]; then printf 'resetting'; return 0; fi
  mins=$(( (diff + 59) / 60 ))
  hours=$(( mins / 60 ))
  if [ "$hours" -ge 24 ]; then
    days=$(( hours / 24 ))
    rem=$(( hours % 24 ))
    if [ "$rem" -eq 0 ]; then printf '%dd' "$days"; else printf '%dd %dh' "$days" "$rem"; fi
  elif [ "$hours" -gt 0 ]; then
    rem=$(( mins % 60 ))
    if [ "$rem" -eq 0 ]; then printf '%dh' "$hours"; else printf '%dh %dm' "$hours" "$rem"; fi
  else
    printf '%dm' "$mins"
  fi
}

reset_label() {
  local epoch="$1" reset="$2"
  if [ "$epoch" = "-" ]; then
    printf 'Not started'
  elif [ "$reset" = "resetting" ]; then
    printf 'Resetting'
  else
    printf 'Resets in %s' "$reset"
  fi
}

iso_date() {
  local epoch="$1"
  if [ "$epoch" = "-" ]; then printf 'null'; return 0; fi
  perl -MPOSIX=strftime -e 'print "\"", strftime("%Y-%m-%dT%H:%M:%SZ", gmtime($ARGV[0])), "\"";' "$epoch"
}

json_reset() {
  local epoch="$1" reset="$2"
  if [ "$epoch" = "-" ]; then printf 'null'; else printf '"%s"' "$reset"; fi
}

repeat_char() {
  local n="$1" c="$2" out="" i=0
  while [ "$i" -lt "$n" ]; do out="${out}${c}"; i=$((i+1)); done
  printf '%s' "$out"
}

filled_cells() {
  local pct="$1" width="$2" n
  n="$(LC_NUMERIC=C perl -e 'printf "%.0f", $ARGV[0] * $ARGV[1] / 100' "$pct" "$width")"
  [ "$n" -gt "$width" ] && n="$width"
  [ "$n" -lt 0 ] && n=0
  printf '%s' "$n"
}

# -------------------------------------------------------------- dispatch ----
# raw dumps the API response and stops; it never touches the cache or parser.
if [ "$FORMAT" = "raw" ]; then
  raw="$(fetch_json)" || exit 1
  if [ -n "$SAVE_JSON" ]; then printf '%s\n' "$raw" > "$SAVE_JSON"; fi
  printf '%s\n' "$raw"
  exit 0
fi

if [ "$FORMAT" = "tmux" ]; then
  PARSED="$(get_data 2>/dev/null)"
  if [ -z "$PARSED" ]; then
    printf '#[fg=%s]n/a\n' "$(thm @thm_red '#f38ba8')"
    exit 0
  fi
else
  PARSED="$(get_data)" || exit 1
  [ -n "$PARSED" ] || die "no usage data available"
fi

IFS='|' read -r STALE U5 L5 P5 R5 UW LW PW RW UM LM PM RM <<< "$PARSED"

NOW="${NOW:-$(date +%s)}"
RESET5="$(fmt_reset "$R5")"
RESETW="$(fmt_reset "$RW")"
RESETM="$(fmt_reset "$RM")"

case "$FORMAT" in
  percent)
    MAXP="$P5"
    [ "$PW" -gt "$MAXP" ] && MAXP="$PW"
    [ "$PM" -gt "$MAXP" ] && MAXP="$PM"
    printf '%s\n' "$MAXP"
    ;;
  json)
    printf '{"fiveHour":{"usedMicroCents":%s,"limitMicroCents":%s,"percent":%s,"resetsAt":%s,"resetsIn":%s},"week":{"usedMicroCents":%s,"limitMicroCents":%s,"percent":%s,"resetsAt":%s,"resetsIn":%s},"month":{"usedMicroCents":%s,"limitMicroCents":%s,"percent":%s,"resetsAt":%s,"resetsIn":%s},"stale":%s}\n' \
      "$U5" "$L5" "$P5" "$(iso_date "$R5")" "$(json_reset "$R5" "$RESET5")" \
      "$UW" "$LW" "$PW" "$(iso_date "$RW")" "$(json_reset "$RW" "$RESETW")" \
      "$UM" "$LM" "$PM" "$(iso_date "$RM")" "$(json_reset "$RM" "$RESETM")" \
      "$([ "$STALE" = "1" ] && printf 'true' || printf 'false')"
    ;;
  bar)
    bar_line() {
      local label="$1" pct="$2" epoch="$3" reset="$4"
      local filled bar label_reset
      filled="$(filled_cells "$pct" "$BAR_WIDTH")"
      bar="$(repeat_char "$filled" '#')$(repeat_char "$((BAR_WIDTH - filled))" '-')"
      if [ "$epoch" = "-" ]; then label_reset="Not started"
      elif [ "$reset" = "resetting" ]; then label_reset="Resetting"
      else label_reset="Resets in $reset"
      fi
      printf '%-13s [%s] %3s%%  %s\n' "$label" "$bar" "$pct" "$label_reset"
    }
    bar_line "5-hour window" "$P5" "$R5" "$RESET5"
    bar_line "Weekly" "$PW" "$RW" "$RESETW"
    bar_line "Monthly" "$PM" "$RM" "$RESETM"
    ;;
  tmux)
    C_MUTED="$(thm @thm_overlay_1 '#7f849c')"
    C_BLUE="$(thm @thm_blue '#89b4fa')"
    C_YELLOW="$(thm @thm_yellow '#f9e2af')"
    C_RED="$(thm @thm_red '#f38ba8')"

    color_for() {
      local p="$1"
      if [ "$p" -gt "$CRIT" ]; then printf '%s' "$C_RED"
      elif [ "$p" -ge "$WARN" ]; then printf '%s' "$C_YELLOW"
      else printf '%s' "$C_BLUE"; fi
    }

    OUT="#[fg=${C_MUTED}]5h #[fg=$(color_for "$P5")]${P5}%"
    OUT="${OUT}  #[fg=${C_MUTED}]wk #[fg=$(color_for "$PW")]${PW}%"
    OUT="${OUT}  #[fg=${C_MUTED}]mo #[fg=$(color_for "$PM")]${PM}%"
    [ "$STALE" = "1" ] && OUT="${OUT}#[fg=${C_MUTED}]!"
    printf '%s\n' "$OUT"
    ;;
  text)
    printf 'OpenCode Go usage\n'
    printf '  5-hour window: %3s%%  %s\n' "$P5" "$(reset_label "$R5" "$RESET5")"
    printf '  Weekly:        %3s%%  %s\n' "$PW" "$(reset_label "$RW" "$RESETW")"
    printf '  Monthly:       %3s%%  %s\n' "$PM" "$(reset_label "$RM" "$RESETM")"
    if [ "$STALE" = "1" ]; then printf '  (stale cache — refresh failed)\n'; fi
    ;;
esac

exit 0
