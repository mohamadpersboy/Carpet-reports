#!/usr/bin/env bash
# Local regression tests for shanilo-audit.sh. No VPS or production resources are touched.
# Usage: bash scripts/vps/test-shanilo-audit.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="${AUDIT_SCRIPT:-$HERE/scripts/vps/shanilo-audit.sh}"
[[ -f "$S" ]] || S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shanilo-audit.sh"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
PASS=0; FAIL=0
ok() {
  local label="$1"; shift
  if "$@"; then PASS=$((PASS+1)); echo "ok   $label"; else FAIL=$((FAIL+1)); echo "FAIL $label"; fi
}
contains() { grep -E "$2" "$1" >/dev/null; }
not_contains() { ! grep -E "$2" "$1" >/dev/null; }

ok "bash syntax" bash -n "$S"
if command -v shellcheck >/dev/null 2>&1; then
  ok "ShellCheck" shellcheck -S warning "$S" "$0"
else echo "skip ShellCheck (not installed)"; fi
ok "no database client/backup/restore commands" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "^[[:space:]]*(mongosh|mongodump|mongorestore|mongo[[:space:]])|mongodb://"' _ "$S"
ok "no destructive Docker/systemctl commands" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "docker (rm|rmi|stop|kill|prune|system prune|volume rm|network rm|exec|run|restart)|systemctl (stop|start|restart|disable|enable|mask)"' _ "$S"
ok "no reading process arguments or environment" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "/proc/.*/(cmdline|environ)|ps .*args|ps .*command|Config.Env"' _ "$S"
ok "no name-prefix classification rule (case or equality form)" bash -c "! grep -E 'case.*storefront\\*|\\[\\[.*(nm|name).*== *storefront\\*' \"\$1\"" _ "$S"

# Report-path safety tests (use a private directory; only test artifacts are created).
mkdir -p "$W/out"; chmod 700 "$W/out"
OUT="$W/out/report.txt"
ok "creates report with mode 600" bash -c 'timeout 2 env AUDIT_OUT="$1" bash "$2" --no-du >/dev/null 2>&1 || true; [[ -f "$1" && "$(stat -c %a "$1")" == 600 ]]' _ "$OUT" "$S"
ok "does not overwrite existing report" bash -c '! AUDIT_OUT="$1" bash "$2" --no-du >/dev/null 2>&1' _ "$OUT" "$S"
ln -s "$W/target" "$W/out/link"
ok "refuses symlink output" bash -c '! AUDIT_OUT="$1" bash "$2" >/dev/null 2>&1 && [[ ! -e "$3" ]]' _ "$W/out/link" "$S" "$W/target"
mkdir -p "$W/open"; chmod 777 "$W/open"
ok "refuses group/world-writable report directory" bash -c '! AUDIT_OUT="$1/report.txt" bash "$2" >/dev/null 2>&1' _ "$W/open" "$S"
ok "print-report-path creates no directory" bash -c 'p=$(AUDIT_DIR="$1" bash "$2" --print-report-path) && [[ ! -e "$1" && "$p" == "$1/"* ]]' _ "$W/not-created" "$S"
ok "rejects relative report path" bash -c '! (cd "$1" && AUDIT_OUT=relative.txt bash "$2" >/dev/null 2>&1) && [[ ! -e "$1/relative.txt" ]]' _ "$W" "$S"

# Evidence-policy regression tests are static and deliberately guard against reintroducing name-only signals.
ok "Docker policy requires two independent Carpet signals" contains "$S" 'image_signal \+ compose_signal \+ mount_signal >= 2'
ok "Compose project must be paired with expected working directory" contains "$S" 'is_under "\$workdir" /opt/storefront'
ok "bind mounts are evaluated as evidence" contains "$S" 'mount_signal=1'
ok "container cgroup classification reuses container verdict" contains "$S" 'CCLASS\[\$cid\]'
ok "socket classification uses same container verdict" contains "$S" 'CCLASS\[\$cid\]'
ok "Docker inspect never requests Config.Env" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "\\.Config\\.(Env|Cmd|Entrypoint)"' _ "$S"
ok "old host mongod needs both replica set and dbPath" contains "$S" 'MONGO_RS" == shaniloTestRS && "\$MONGO_DBPATH" == /var/lib/mongodb'
ok "unknown remains explicit default for unproven Docker resources" contains "$S" 'CCLASS\["\$k"\]=UNKNOWN'
ok "report explains limited writes accurately" contains "$S" 'one report file and one short-lived private temporary file'


# ---- additional static guards ------------------------------------------------------------------------------------------
ok "no /dev/tcp or network client use" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "/dev/(tcp|udp)|(^|[[:space:];|])(nc|ncat|curl|wget|ssh|telnet)[[:space:]]"' _ "$S"
ok "no firewall/sysctl/cron/nginx/THP mutation" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "(ufw|iptables|nft|sysctl|crontab|nginx)[[:space:]]+(-|[a-z]+ )|/sys/kernel/mm/transparent_hugepage.*>|nginx -[st]|crontab -[eri]"' _ "$S"
ok "no .env file read" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "\.env"' _ "$S"
ok "only bind mounts count as mount evidence" contains "$S" 'if eq \.Type \\"bind\\"|if eq \.Type "bind"'
ok "Carpet+Shanilo evidence conflict stays UNKNOWN" contains "$S" 'conflicting Carpet and Shanilo evidence'
ok "help prints and creates nothing" bash -c 'd="$1/helpdir"; AUDIT_DIR="$d" bash "$2" --help | grep -q Usage && [[ ! -e "$d" ]]' _ "$W" "$S"
ok "rejects invalid user name" bash -c '! bash "$1" --shanilo-user "a;b" --print-report-path >/dev/null 2>&1' _ "$S"
ok "rejects unknown option" bash -c '! bash "$1" --nope >/dev/null 2>&1' _ "$S"
ok "rejects option without value" bash -c '! bash "$1" --carpet-user >/dev/null 2>&1' _ "$S"

# ---- report path / permission tests (extended) -------------------------------------------------------------------------
echo "KEEP" > "$W/victim"; ln -s "$W/victim" "$W/out/victim-link"
ok "symlink to existing file is refused and target untouched" bash -c '! AUDIT_OUT="$1" bash "$2" --no-du >/dev/null 2>&1 && [[ "$(cat "$3")" == KEEP ]]' _ "$W/out/victim-link" "$S" "$W/victim"
mkdir -p "$W/real-dir"; chmod 700 "$W/real-dir"; ln -s "$W/real-dir" "$W/dir-link"
ok "symlinked report directory is refused" bash -c '! AUDIT_OUT="$1/r.txt" bash "$2" --no-du >/dev/null 2>&1 && [[ -z "$(ls -A "$3")" ]]' _ "$W/dir-link" "$S" "$W/real-dir"
ok "new report directory gets mode 700 and report 600" bash -c 'timeout 60 env AUDIT_DIR="$1/fresh" bash "$2" --no-du >/dev/null 2>&1; [[ "$(stat -c %a "$1/fresh")" == 700 && "$(stat -c %a "$1"/fresh/shanilo-audit-*.txt)" == 600 ]]' _ "$W" "$S"
mkdir -p "$W/exist755"; chmod 755 "$W/exist755"
ok "existing 755 directory is accepted and its mode is not changed" bash -c 'timeout 60 env AUDIT_DIR="$1" bash "$2" --no-du >/dev/null 2>&1; [[ "$(stat -c %a "$1")" == 755 ]] && ls "$1"/shanilo-audit-*.txt >/dev/null' _ "$W/exist755" "$S"
ok "refuses to create a report directory inside the repository (and creates none)" bash -c '! AUDIT_DIR="$1/scripts/vps/_audit_tmp" bash "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$1/scripts/vps/_audit_tmp" ]]' _ "$HERE" "$S"
mkdir -p "$W/gitrepo"; git init -q "$W/gitrepo" 2>/dev/null; chmod 700 "$W/gitrepo"
ok "refuses report directory inside another git repository" bash -c '! AUDIT_OUT="$1/r.txt" bash "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$1/r.txt" ]]' _ "$W/gitrepo" "$S"
if [[ "$(id -u)" == 0 ]]; then
  mkdir -p "$W/foreign"; chmod 700 "$W/foreign"; chown 12345 "$W/foreign" 2>/dev/null
  ok "refuses report directory owned by another user" bash -c '! AUDIT_OUT="$1/r.txt" bash "$2" --no-du >/dev/null 2>&1' _ "$W/foreign" "$S"
else echo "skip foreign-owner directory test (needs root)"; fi

# ---- rich synthetic environment ----------------------------------------------------------------------------------------
# Synthetic docker/ss/systemctl shims + decoy processes + fake /proc/<pid>/cgroup (cgroup v2 systemd layout).
# Every secret-like value contains "SYNTH". Nothing real is touched; every shim logs its calls.
FB="$W/fb"; mkdir -p "$FB" "$W/tmp" "$W/procroot" "$W/rich" "$W/bin"; chmod 700 "$W/rich" "$W/tmp"
export DOCKER_LOG="$W/docker.log" SYSTEMCTL_LOG="$W/systemctl.log" FORBIDDEN_LOG="$W/forbidden.log"
: > "$DOCKER_LOG"; : > "$SYSTEMCTL_LOG"; : > "$FORBIDDEN_LOG"
PIDS=(); cleanup() { for p in "${PIDS[@]:-}"; do [[ -n "$p" ]] && kill "$p" 2>/dev/null; done; rmdir "$HERE/scripts/vps/_audit_tmp" 2>/dev/null; rm -rf "$W"; }; trap cleanup EXIT
PY3="$(readlink -f "$(command -v python3)")"
ln -s "$PY3" "$W/bin/node"; ln -s "$PY3" "$W/bin/mongod"
BIG='import time; a = b"x" * (150 * 2**20); time.sleep(120)'
SYNTHCANARYENV=SYNTHCANARYENV_VALUE "$W/bin/node" -c "$BIG  # SYNTHCANARYARG_VALUE" & P_CAR=$!; PIDS+=("$P_CAR")
"$W/bin/mongod" -c "$BIG" & P_MC=$!; PIDS+=("$P_MC")
"$W/bin/mongod" -c "$BIG" & P_MH=$!; PIDS+=("$P_MH")
ID_B="bbbbbbbbbbbb2222222222222222222222222222222222222222222222222222"
ID_E="eeeeeeeeeeee5555555555555555555555555555555555555555555555555555"
for pair in "$P_CAR:$ID_B" "$P_MC:$ID_E"; do
  mkdir -p "$W/procroot/${pair%%:*}"; echo "0::/system.slice/docker-${pair#*:}.scope" > "$W/procroot/${pair%%:*}/cgroup"
done
cat > "$W/mongod-shanilo.conf" <<'CF'
storage:
  dbPath: /var/lib/mongodb
replication:
  replSetName: shaniloTestRS
CF
cat > "$W/mongod-partial.conf" <<'CF'
storage:
  dbPath: /var/lib/mongodb
replication:
  replSetName: someOtherRS
CF
cat > "$FB/docker" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$DOCKER_LOG"
[[ "${FAKE_DOCKER_DENIED:-0}" == 1 ]] && { echo "permission denied" >&2; exit 1; }
case "$*" in *Config.Env*|*Config.Cmd*|*Entrypoint*) echo "SYNTHCONFIGENV_LEAK"; exit 0 ;; esac
case "$1" in
  info) exit 0 ;;
  ps)
    if [[ "$*" == *--no-trunc* ]]; then
      for r in \
        "aaaaaaaaaaaa1111 storefront-pretender" "bbbbbbbbbbbb2222222222222222222222222222222222222222222222222222 carpet-image-mount" \
        "cccccccccccc3333 compose-only" "dddddddddddd4444 compose-and-mount" \
        "eeeeeeeeeeee5555555555555555555555555555555555555555555555555555 mongo-db" "ffffffffffff6666 shanilo-app" \
        "111111111111aaaa conflict-box" "222222222222bbbb dotdot-box" "333333333333cccc svc-token=SYNTHTOKENNAME"; do echo "$r"; done
    elif [[ "$*" == *-a* ]]; then
      printf '%s\n' 'aaaaaaaaaaaa|storefront-pretender|nginx:latest|Up 1 hour' \
        'bbbbbbbbbbbb|carpet-image-mount|ghcr.io/mohamadpersboy/storefront:test|Up 1 hour' \
        'cccccccccccc|compose-only|nginx:latest|Up 1 hour' 'dddddddddddd|compose-and-mount|nginx:latest|Up 1 hour' \
        'eeeeeeeeeeee|mongo-db|mongo:8.0.4|Up 1 hour' 'ffffffffffff|shanilo-app|node:20|Up 1 hour' \
        '111111111111|conflict-box|ghcr.io/mohamadpersboy/x:1|Up 1 hour' '222222222222|dotdot-box|nginx:latest|Up 1 hour' \
        '333333333333|svc-token=SYNTHTOKENNAME|nginx:latest|Up 1 hour'
    else
      printf '%s\n' 'bbbbbbbbbbbb|carpet-image-mount|ghcr.io/mohamadpersboy/storefront:test|Up|0.0.0.0:3000->3000/tcp, :::3000->3000/tcp' \
        'ffffffffffff|shanilo-app|node:20|Up|0.0.0.0:8081->8081/tcp'
    fi ;;
  inspect)
    case "${@: -1}" in
      aaaaaaaaaaaa*) printf '|\n/tmp/foreign\n' ;;
      bbbbbbbbbbbb*) printf '|\n/opt/storefront/repo\n' ;;
      cccccccccccc*) printf 'storefront|/opt/storefront\n/tmp/foreign\n' ;;
      dddddddddddd*) printf 'storefront|/opt/storefront\n/opt/storefront/repo\n' ;;
      eeeeeeeeeeee*) printf 'storefront-mongo|/opt/storefront\n' ;;
      ffffffffffff*) printf '|\n/home/shanilo/app\n' ;;
      111111111111*) printf '|\n/opt/storefront/x\n/home/shanilo/y\n' ;;
      222222222222*) printf 'storefront|/opt/storefront-evil\n/opt/storefront/../etc\n' ;;
      *) printf '|\n' ;;
    esac ;;
  images) printf '%s\n' 'nginx:latest 20MB' 'ghcr.io/mohamadpersboy/storefront:test 100MB' 'https://u:SYNTHURLPASS@reg.example/x:1 5MB' ;;
  volume) echo 'vol-mongo|com.docker.compose.project=storefront-mongo' ;;
  network) echo 'bridge|' ;;
  system) echo 'TYPE TOTAL' ;;
  stats) echo '' ;;
  *) exit 0 ;;
esac
SH
cat > "$FB/ss" <<SH
#!/usr/bin/env bash
case "\$*" in
  *-tulnpH*)
    echo 'tcp LISTEN 0 128 0.0.0.0:3000 0.0.0.0:* users:(("docker-proxy",pid=$$,fd=4))'
    echo 'tcp LISTEN 0 128 0.0.0.0:8081 0.0.0.0:* users:(("docker-proxy",pid=$$,fd=5))'
    echo 'tcp LISTEN 0 128 127.0.0.1:27017 0.0.0.0:* users:(("mongod",pid=$P_MC,fd=7))'
    echo 'tcp LISTEN 0 128 127.0.0.1:27018 0.0.0.0:* users:(("mongod",pid=$P_MH,fd=7))'
    echo 'tcp LISTEN 0 128 0.0.0.0:3001 0.0.0.0:* users:(("node",pid=$P_CAR,fd=9))'
    echo 'tcp LISTEN 0 128 0.0.0.0:9999 0.0.0.0:* users:(("docker-proxy",pid=$$,fd=6))' ;;
esac
SH
cat > "$FB/systemctl" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$SYSTEMCTL_LOG"
case "$1" in
  list-units) printf '%s\n' 'shanilo-app.service loaded active running x' 'carpet-web.service loaded active running x' \
    'storefront.service loaded active running x' 'mongod.service loaded active running x' 'mystery.service loaded active running x' 'shanilo-home.service loaded active running x' ;;
  show)
    case "$2" in
      shanilo-app.service) printf 'User=shanilo\nFragmentPath=/etc/systemd/system/shanilo-app.service\n' ;;
      carpet-web.service) printf 'User=carpetadmin\nFragmentPath=/etc/systemd/system/carpet-web.service\n' ;;
      shanilo-home.service) printf 'User=\nFragmentPath=/home/shanilo/.config/systemd/user/x.service\n' ;;
      *) printf 'User=\nFragmentPath=/etc/systemd/system/%s\n' "$2" ;;
    esac ;;
  is-active) echo active ;;
  is-enabled) echo enabled ;;
esac
SH
for f in mongosh mongo mongodump mongorestore nc ncat ufw iptables ip6tables nft sysctl crontab nginx; do
  printf '#!/usr/bin/env bash\necho "%s $*" >> "$FORBIDDEN_LOG"\n' "$f" > "$FB/$f"
done
chmod 755 "$FB" "$FB"/*
RICH="$W/rich/report.txt"
ok "rich synthetic run completes" bash -c 'TMPDIR="$1" timeout 90 env PATH="$2:$PATH" AUDIT_OUT="$3" AUDIT_PROC_ROOT="$4" AUDIT_MONGOCONF="$5" bash "$6" --no-du >/dev/null 2>&1' _ "$W/tmp" "$FB" "$RICH" "$W/procroot" "$W/mongod-shanilo.conf" "$S"

ok "storefront-looking name alone stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] container:storefront-pretender'
ok "Carpet image plus Carpet mount is CARPET" contains "$RICH" '\[CARPET *\] container:carpet-image-mount'
ok "Compose project + working_dir alone is insufficient" contains "$RICH" '\[UNKNOWN *\] container:compose-only'
ok "Compose project + working_dir + Carpet mount is CARPET" contains "$RICH" '\[CARPET *\] container:compose-and-mount'
ok "official Mongo image + named volume + Compose label stays UNKNOWN (not guessed from name)" contains "$RICH" '\[UNKNOWN *\] container:mongo-db'
ok "Shanilo container with explicit home mount is SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] container:shanilo-app'
ok "Carpet and Shanilo evidence together is UNKNOWN (conflict)" contains "$RICH" '\[UNKNOWN *\] container:conflict-box.*conflicting'
ok "mount path with .. and look-alike working_dir do not count" contains "$RICH" '\[UNKNOWN *\] container:dotdot-box'
ok "process inside Carpet container (cgroup v2) is CARPET via container verdict" contains "$RICH" "\[CARPET *\] pid=$P_CAR:node.*inside container carpet-image-mount"
ok "mongod inside UNKNOWN container stays UNKNOWN" contains "$RICH" "\[UNKNOWN *\] pid=$P_MC:mongod.*inside container mongo-db"
ok "host mongod is classified by mongod.conf, not by container verdict" contains "$RICH" "\[SHANILO_CONFIRMED *\] pid=$P_MH:mongod"
ok "section 9 separates host mongod from container mongod" bash -c 'grep -E "mongod pid=$1 .*inside-container=mongo-db \(not host mongod\)" "$3" >/dev/null && grep -E "mongod pid=$2 .*HOST process" "$3" >/dev/null' _ "$P_MC" "$P_MH" "$RICH"
ok "listening socket of Carpet container follows container verdict" contains "$RICH" '\[CARPET *\] tcp/0\.0\.0\.0:3001/node.*inside container carpet-image-mount'
ok "listening socket of UNKNOWN container is UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/127\.0\.0\.1:27017/mongod.*inside container mongo-db'
ok "docker-proxy port maps to Carpet container" contains "$RICH" '\[CARPET *\] tcp/0\.0\.0\.0:3000/docker-proxy.*published by container carpet-image-mount'
ok "docker-proxy port maps to Shanilo container" contains "$RICH" '\[SHANILO_CONFIRMED *\] tcp/0\.0\.0\.0:8081/docker-proxy.*published by container shanilo-app'
ok "docker-proxy without container mapping stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/0\.0\.0\.0:9999/docker-proxy'
ok "host mongod socket classified by config" contains "$RICH" '\[SHANILO_CONFIRMED *\] tcp/127\.0\.0\.1:27018/mongod'
ok "Shanilo TCP port summary lists confirmed ports" contains "$RICH" 'attributed to Shanilo:.*8081'
ok "Shanilo service by User= is SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] shanilo-app\.service'
ok "Shanilo unit file under home is SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] shanilo-home\.service'
ok "Carpet service by User= is CARPET" contains "$RICH" '\[CARPET *\] carpet-web\.service'
ok "service named storefront without evidence stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] storefront\.service'
ok "mystery service stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] mystery\.service'
ok "host mongod.service needs config proof (Shanilo)" contains "$RICH" '\[SHANILO_CONFIRMED *\] mongod\.service'
ok "named volume stays UNKNOWN even with Compose label" contains "$RICH" '\[UNKNOWN *\] volume:vol-mongo'

# Secret canaries: arguments, environment, Config.Env, secret-looking names and URLs must never reach the report.
ok "process argument canary is not in report" not_contains "$RICH" 'SYNTHCANARYARG'
ok "process environment canary is not in report" not_contains "$RICH" 'SYNTHCANARYENV'
ok "Config.Env canary is not in report" not_contains "$RICH" 'SYNTHCONFIGENV'
ok "secret-looking container name value is redacted" bash -c '! grep -E "SYNTHTOKENNAME" "$1" >/dev/null && grep -E "token=\*\*\*" "$1" >/dev/null' _ "$RICH"
ok "URL credentials are redacted" not_contains "$RICH" 'SYNTHURLPASS'
ok "Docker is called only with read-only subcommands" bash -c '! grep -vE "^(info|ps |inspect |images|volume ls|network ls|system df|stats )" "$1" | grep .' _ "$DOCKER_LOG"
ok "Docker is never asked for Config.Env/Cmd/Entrypoint, exec, rm, stop, run, logs" bash -c '! grep -E "Config\.(Env|Cmd)|Entrypoint|^(exec|rm|rmi|stop|kill|restart|run|prune|logs|cp|pull|start|volume rm|network rm|system prune)" "$1"' _ "$DOCKER_LOG"
ok "systemctl is called only with read-only subcommands" bash -c '! grep -vE "^(list-units|list-unit-files|show|is-active|is-enabled|--failed|list-timers)" "$1" | grep .' _ "$SYSTEMCTL_LOG"
ok "no MongoDB client, firewall, sysctl, cron or nginx command was run" bash -c '[[ ! -s "$1" ]]' _ "$FORBIDDEN_LOG"
ok "report mode is 600 and last line is the saved-path line (output fully flushed)" bash -c '[[ "$(stat -c %a "$1")" == 600 ]] && tail -1 "$1" | grep -q "report saved:"' _ "$RICH"
ok "summary section present" contains "$RICH" '11\. SUMMARY'
ok "no temporary files left behind" bash -c '[[ -z "$(ls -A "$1")" ]]' _ "$W/tmp"

# Policy: host mongod config must prove BOTH replica set and dbPath.
RICH2="$W/rich/report2.txt"
bash -c 'timeout 90 env PATH="$1:$PATH" AUDIT_OUT="$2" AUDIT_PROC_ROOT="$3" AUDIT_MONGOCONF="$4" bash "$5" --no-du >/dev/null 2>&1' _ "$FB" "$RICH2" "$W/procroot" "$W/mongod-partial.conf" "$S"
ok "mongod with only dbPath matching stays UNKNOWN" contains "$RICH2" '\[UNKNOWN *\] host-mongod:27017'

# No Root: simulate unprivileged run (Docker denied) when possible.
if [[ "$(id -u)" == 0 ]] && command -v setpriv >/dev/null 2>&1; then
  chmod 711 "$W"; mkdir -p "$W/nbhome"; chown 65534:65534 "$W/nbhome"
  bash -c 'setpriv --reuid=65534 --regid=65534 --clear-groups env HOME="$1/nbhome" PATH="$2:$PATH" FAKE_DOCKER_DENIED=1 timeout 90 bash "$3" --no-du >"$1/nb.out" 2>&1' _ "$W" "$FB" "$S"
  ok "non-root run completes with notices and default report path under HOME" bash -c 'grep -q "NOTE: not root" "$1/nb.out" && grep -q "NOTE: Docker unavailable" "$1/nb.out" && ls "$1"/nbhome/.local/state/vps-audit/shanilo-audit-*.txt >/dev/null' _ "$W"
  ok "non-root report dir is 700 and report is 600" bash -c '[[ "$(stat -c %a "$1/nbhome/.local/state/vps-audit")" == 700 && "$(stat -c %a "$1"/nbhome/.local/state/vps-audit/*.txt)" == 600 ]]' _ "$W"
else echo "skip non-root test (needs root + setpriv)"; fi

# Missing tools: no docker, ss, systemctl, dpkg, ps, free, git. The audit must still finish and say what is missing.
LF="$W/linkfarm"; mkdir -p "$LF"
for c in bash env dirname basename id date stat realpath mktemp sed tee awk grep cut sort head tr readlink timeout find df nproc rm mkdir chmod cat getent ls wc uniq sleep hostname uname touch tail; do
  p="$(command -v "$c" 2>/dev/null)" && ln -sf "$p" "$LF/$c"
done
ok "run without docker/ss/systemctl/dpkg/ps/free/git completes" bash -c 'timeout 90 env PATH="$1" AUDIT_OUT="$2" "$1/bash" "$3" --no-du >/dev/null 2>&1' _ "$LF" "$W/rich/missing.txt" "$S"
ok "missing-tools report says Docker is unavailable and still has a summary" bash -c 'grep -q "NOTE: Docker unavailable" "$1" && grep -q "11\. SUMMARY" "$1"' _ "$W/rich/missing.txt"

echo
echo "passed=$PASS failed=$FAIL"
[[ "$FAIL" == 0 ]]
