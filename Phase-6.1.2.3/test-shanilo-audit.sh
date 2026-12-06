#!/usr/bin/env bash
# Local regression tests for shanilo-audit.sh (Phase 6.1.2.3). No VPS, no real host data, no production resources.
# Every audit run below uses TEST MODE: AUDIT_ROOTFS points at a synthetic tree built by shanilo-audit-fixture.sh and all
# live commands (docker, systemctl, ps, ss, dpkg, id, getent, stat, find, du, free ...) are PATH shims. Every planted secret
# is synthetic ("ZZCANARY-*"). Groups: A static, B report path/permissions, C secrets, D classification, E host/container
# mongod, F Docker evidence policy, G test-mode safety, H unprivileged / missing tools, M mutation checks.
# Usage: bash scripts/vps/test-shanilo-audit.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="${AUDIT_SCRIPT:-$HERE/scripts/vps/shanilo-audit.sh}"
[[ -f "$S" ]] || S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shanilo-audit.sh"
FIXB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shanilo-audit-fixture.sh"
W="$(mktemp -d)"; chmod 711 "$W"
PASS=0; FAIL=0; declare -A GP=() GF=()
cleanup() { rmdir "$HERE/scripts/vps/_audit_tmp" 2>/dev/null; rm -rf "$W"; }; trap cleanup EXIT
ok() { # group label cmd...
  local g="$1" label="$2"; shift 2
  if "$@"; then PASS=$((PASS+1)); GP[$g]=$(( ${GP[$g]:-0}+1 )); echo "ok   [$g] $label"
  else FAIL=$((FAIL+1)); GF[$g]=$(( ${GF[$g]:-0}+1 )); GP[$g]=${GP[$g]:-0}; echo "FAIL [$g] $label"; fi
}
contains() { grep -E "$2" "$1" >/dev/null; }
not_contains() { ! grep -E "$2" "$1" >/dev/null; }
notfixed() { ! grep -qF -- "$2" "$1"; }

# ---------------------------------------------------------------- A. static guards
BAD='(^|[;&|( ]|\$\()(rm|rmdir|mv|kill|pkill|killall|chmod -R|chown|truncate|dd|mkfs|iptables|ufw|sysctl|userdel|deluser|mongosh|mongo|mongodump|mongorestore|curl|wget|ssh|scp|apt|apt-get|dpkg -[ir]|docker (rm|rmi|stop|kill|prune|system prune|volume rm|network rm|run|exec|compose|pull|start|restart))[ ;|)]'
ok A "bash syntax: audit script" bash -n "$S"
ok A "bash syntax: fixture builder and this test" bash -c 'bash -n "$1" && bash -n "$2"' _ "$FIXB" "${BASH_SOURCE[0]}"
if command -v shellcheck >/dev/null 2>&1; then ok A "ShellCheck -S warning (audit, fixture, test)" shellcheck -S warning "$S" "$FIXB" "${BASH_SOURCE[0]}"
else echo "skip ShellCheck (not installed) -> NOT VERIFIED"; fi
ok A "no forbidden command in script (rm/mv/kill/chown/curl/ssh/mongo*/docker mutations ...)" bash -c '! grep -nE "$2" <(grep -vE "^[[:space:]]*#" "$1" | sed -E "s/\"[^\"]*\"//g") >/dev/null' _ "$S" "$BAD"
ok A "no systemctl mutating verb" bash -c '! grep -E "systemctl +(stop|start|restart|disable|enable|mask|kill|daemon-reload|reload)" "$1" >/dev/null' _ "$S"
ok A "never cats .env, never asks ps for args, never reads cmdline/environ" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "cat +[^ ]*\.env|ps [^|]*(args|cmd|command)|/proc/[^ ]*(cmdline|environ)|\.env"' _ "$S"
ok A "docker inspect only ever touches Config.Labels (never Env/Cmd/Entrypoint)" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -oE "\.Config\.[A-Za-z]+" | grep -vx "\.Config\.Labels"' _ "$S"
ok A "Config.Labels is read only through the two named Compose labels (every occurrence)" bash -c 'n=$(grep -vE "^[[:space:]]*#" "$1" | grep -oE "(index +)?\.Config\.Labels( +\"[^\"]*\")?" | wc -l); [[ "$n" == 2 ]] && ! grep -vE "^[[:space:]]*#" "$1" | grep -oE "(index +)?\.Config\.Labels( +\"[^\"]*\")?" | grep -vxE "index \.Config\.Labels \"com\.docker\.compose\.project(\.working_dir)?\""' _ "$S"
ok A "no SSH, no connection to MongoDB, no /dev/tcp" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "(^|[ ;|])(ssh|scp|nc|ncat|telnet|curl|wget|mongosh|mongo|mongodump|mongorestore)( |\$)|mongodb://|/dev/(tcp|udp)"' _ "$S"
ok A "no firewall/sysctl/cron/nginx/THP mutation" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "(ufw|iptables|nft|sysctl|crontab|nginx)[[:space:]]+(-|[a-z]+ )|transparent_hugepage.*>|nginx -[st]|crontab -[eri]"' _ "$S"
ok A "no name-prefix classification rule (case or equality form, any name variable)" bash -c '! grep -vE "^[[:space:]]*#" "$1" | grep -E "(^|[^/])(storefront|shanilo|carpet)\*|case +\"?\\\$\{?(name|nm|cn|n)\}?\"? .*(storefront|shanilo|carpet)|\[\[ +\"?\\\$\{?(name|nm|cn|n)\}?\"? +(==|=~) +\"?\*?(storefront|shanilo|carpet)"' _ "$S"
ok F "Docker policy requires two independent Carpet signals" contains "$S" 'image_signal \+ compose_signal \+ mount_signal >= 2'
ok F "Compose project must be paired with expected working directory" contains "$S" 'is_under "\$workdir" /opt/storefront'
ok F "only bind mounts count as mount evidence" contains "$S" 'if eq \.Type "bind"'
ok F "Carpet+Shanilo evidence conflict is UNKNOWN" contains "$S" 'conflicting Carpet and Shanilo evidence'
ok F "container cgroup classification reuses container verdict" contains "$S" 'CCLASS\[\$cid\]'
ok F "socket classification uses same container verdict" contains "$S" 'CCLASS\[\$cid\]'
ok F "unknown remains explicit default for unproven Docker resources" contains "$S" 'CCLASS\["\$k"\]=UNKNOWN'
ok E "host mongod needs both replica set and dbPath" contains "$S" 'MONGO_RS" == shaniloTestRS && "\$MONGO_DBPATH" == /var/lib/mongodb'
ok A "script documents its limited writes accurately" contains "$S" 'one report file and one short-lived private temporary file'

# ---------------------------------------------------------------- fixture + wrapper
FX="$W/fx"
ok G "fixture builder runs" bash "$FIXB" "$FX" >/dev/null
RUNA="$W/run-audit.sh"
printf '#!/usr/bin/env bash\nexec env "PATH=%s/bin:$PATH" "AUDIT_ROOTFS=%s/root" bash "%s" "$@"\n' "$FX" "$FX" "$S" > "$RUNA"; chmod 755 "$RUNA"
ok G "fixture refuses a non-empty directory" bash -c '! bash "$1" "$2" >/dev/null 2>&1' _ "$FIXB" "$FX"
ok G "fixture contains no real-looking credentials other than ZZCANARY markers" bash -c '! grep -rIE "ghp_|github_p[a]t_|AKIA[0-9A-Z]{12}|BEGIN (RSA|OPENSSH|EC) PRIVATE" "$1"' _ "$FX"
mkdir -p "$W/tmp"; chmod 700 "$W/tmp"
snap() { # content hash + mode/owner/type/symlink target of everything below the fixture root
  { (cd "$FX/root" && find . -type f -exec sha256sum {} +); (cd "$FX/root" && find . -printf '%p %m %U:%G %y %l\n'); } | sort | sha256sum
}
real_snap() { { sha256sum /etc/passwd 2>/dev/null; ls -la /etc/cron.d /home /opt 2>/dev/null; } | sha256sum; }
BEFORE="$(snap)"; REAL_BEFORE="$(real_snap)"
mkdir -p "$W/out"; chmod 700 "$W/out"
RICH="$W/out/report.txt"
TMPDIR="$W/tmp" timeout 120 env AUDIT_OUT="$RICH" "$RUNA" > "$W/stdout.txt" 2>&1; RC=$?
sleep 1

# ---------------------------------------------------------------- G. test-mode safety
ok G "rich fixture run exits 0" test "$RC" = 0
ok G "report states TEST MODE on its very first line" bash -c 'head -1 "$1" | grep -q "^TEST MODE:"' _ "$RICH"
ok G "fixture tree unchanged: hashes, permissions, owners, symlinks" test "$BEFORE" = "$(snap)"
ok G "real host unchanged (passwd hash, cron.d/home/opt listings)" test "$REAL_BEFORE" = "$(real_snap)"
ok B "report saved equals the printed output (stdout+stderr), byte for byte" cmp -s "$W/stdout.txt" "$RICH"
ok B "report mode is 600" test "$(stat -c %a "$RICH")" = 600
ok B "no temporary files left behind" bash -c '[[ -z "$(ls -A "$1")" ]]' _ "$W/tmp"
ok B "report ends with the saved-path line (output fully flushed)" bash -c 'tail -1 "$1" | grep -q "report saved:"' _ "$RICH"
for bad in "$W/not-there" "relative/dir" "/" "$FX/root/" ""; do
  ok G "AUDIT_ROOTFS='${bad/$W/<tmp>}' is refused, no fallback, no report" bash -c 'rm -f "$3"; ! env "PATH=$4/bin:$PATH" "AUDIT_ROOTFS=$1" AUDIT_OUT="$3" bash "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$3" ]]' _ "$bad" "$S" "$W/out/never.txt" "$FX"
done
mkdir -p "$W/emptyroot"
ok G "AUDIT_ROOTFS without fixture marker is refused" bash -c '! env "PATH=$3/bin:$PATH" "AUDIT_ROOTFS=$1" AUDIT_OUT="$W/out/never2.txt" bash "$2" >/dev/null 2>&1 && [[ ! -e "$W/out/never2.txt" ]]' _ "$W/emptyroot" "$S" "$FX"
mkdir -p "$W/partial/root"; echo shanilo-audit-test-fixture > "$W/partial/root/.audit-test-rootfs"; mkdir -p "$W/partial/root"/{etc,home,opt,var}
ok G "incomplete AUDIT_ROOTFS (no proc) is refused" bash -c '! env "PATH=$3/bin:$PATH" "AUDIT_ROOTFS=$1" AUDIT_OUT="$4" bash "$2" >/dev/null 2>&1 && [[ ! -e "$4" ]]' _ "$W/partial/root" "$S" "$FX" "$W/out/never3.txt"
ln -s "$FX/root" "$W/rootlink"
ok G "symlinked AUDIT_ROOTFS is refused" bash -c '! env "PATH=$3/bin:$PATH" "AUDIT_ROOTFS=$1" AUDIT_OUT="$4" bash "$2" >/dev/null 2>&1 && [[ ! -e "$4" ]]' _ "$W/rootlink" "$S" "$FX" "$W/out/never4.txt"
ok G "without AUDIT_ROOTFS the report has no TEST MODE line (production path)" bash -c 'out=$(env -u AUDIT_ROOTFS bash "$1" --print-report-path); [[ "$out" == /* ]]' _ "$S"
# Proof that test mode touches only fixture paths: xtrace of every file-reading command.
XT="$W/xtrace.log"
bash -c 'exec 9>"$1"; BASH_XTRACEFD=9 PS4="+ " env "PATH=$2/bin:$PATH" "AUDIT_ROOTFS=$2/root" AUDIT_OUT="$3" bash -x "$4" >/dev/null 2>&1' _ "$XT" "$FX" "$W/out/xtrace-report.txt" "$S"
ok G "xtrace captured" test -s "$XT"
ok G "test mode: no file-reading command is given a real host path (only fixture paths)" bash -c '! grep -E "^\++ (grep|awk|stat|du|ls|readlink|realpath|cat|cut|head|find|\[\[ -[defrL]|\[ -[defrL]) .*[ \"=]/(etc|home|opt|var|srv|proc|sys|root|usr|lib)/" "$1" | grep -vE "^\++ (dpkg)|^\++ grep -qE? /opt/storefront "' _ "$XT"

# ---------------------------------------------------------------- C. no secret disclosure (stdout, stderr and report)
while read -r canary; do
  [[ -n "$canary" ]] || continue
  ok C "'$canary' absent from stdout/stderr and report" bash -c '! grep -qF -- "$1" "$2" "$3"' _ "$canary" "$W/stdout.txt" "$RICH"
done < "$FX/canaries.txt"
for t in 'MONGODB_URI' 'admin:' 'AAAA' 'Bearer' 'proxy_pass' 'server_name' 'run.sh' 'keyFile' '10.0.0.5' 'password=' 'SECRET='; do
  ok C "structural marker '$t' absent from stdout and report" bash -c '! grep -qF -- "$1" "$2" "$3"' _ "$t" "$W/stdout.txt" "$RICH"
done
ok C "secret-looking container name and image credentials are redacted in the output" bash -c 'grep -q "svc-token=\*\*\*" "$1" && grep -q "https://\*\*\*@reg.example" "$1"' _ "$RICH"
ok C "redaction filter masks URI credentials, token=, password:, Bearer (unit test of the filter itself)" bash -c '
  f="$(sed -n "/^redact() {/,/^}/p" "$1")"; [[ -n "$f" ]] || exit 1
  out="$(bash -c "$f; printf \"mongodb://u:pw1@h/db token=abc123 password: hunter2 Bearer abcdefghijkl api_key=K9\n\" | redact")"
  ! grep -qE "pw1|abc123|hunter2|abcdefghijkl|K9" <<<"$out" && grep -q "\*\*\*" <<<"$out"' _ "$S"
ok C "Docker was never asked for Config.Env/Cmd/Entrypoint (call log)" bash -c '! grep -E "Config\.(Env|Cmd)|Entrypoint" "$1"' _ "$FX/logs/docker.log"
ok C "Docker was asked for Compose labels only by key (no whole Config.Labels map)" bash -c '! grep -E "\{\{\.Config\.Labels\}\}" "$1" && grep -q "index .Config.Labels" "$1"' _ "$FX/logs/docker.log"
ok C "Docker is called only with read-only subcommands" bash -c '! grep -vE "^(info|ps |inspect |images|volume ls|network ls|system df|stats )" "$1" | grep .' _ "$FX/logs/docker.log"
ok C "Docker never exec/rm/stop/kill/run/restart/prune/logs/cp/pull" bash -c '! grep -E "^(exec|rm|rmi|stop|kill|restart|run|prune|logs|cp|pull|start|volume rm|network rm|system prune)" "$1"' _ "$FX/logs/docker.log"
ok C "systemctl is called only with read-only subcommands" bash -c '! grep -vE "^(list-units|list-unit-files|show|is-active|is-enabled|--failed|list-timers)" "$1" | grep .' _ "$FX/logs/systemctl.log"
ok C "no MongoDB client, firewall, sysctl, crontab or nginx command was executed" test ! -s "$FX/logs/forbidden.log"

# ---------------------------------------------------------------- D. classification evidence (service/process/socket/cron/nginx/dirs)
ok D "unit with User=shanilo => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] shanilo-app\.service'
ok D "unit file under Shanilo home => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] shanilo-home\.service'
ok D "unit with User=carpetadmin => CARPET" contains "$RICH" '\[CARPET *\] carpet-web\.service'
ok D "unit named storefront without evidence => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] storefront\.service'
ok D "unit with no evidence => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] mystery\.service'
ok D "package-owned unit => SHARED" contains "$RICH" '\[SHARED *\] ssh\.service.*openssh-server'
ok D "process owned by Shanilo => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] pid=501:node'
ok D "process owned by carpetadmin => CARPET" contains "$RICH" '\[CARPET *\] pid=508:worker'
ok D "process with a package-owned binary => SHARED" contains "$RICH" '\[SHARED *\] pid=509:cron.*package cron'
ok D "unknown process => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] pid=503:weirdd'
ok D "port of Shanilo process => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] tcp/127\.0\.0\.1:4100/node'
ok D "port of Carpet-owned process => CARPET" contains "$RICH" '\[CARPET *\] tcp/0\.0\.0\.0:5000/worker'
ok D "port of package-owned binary => SHARED" contains "$RICH" '\[SHARED *\] tcp/0\.0\.0\.0:6000/cron'
ok D "port of unknown process => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/0\.0\.0\.0:8888/weirdd'
ok D "Shanilo TCP port summary lists confirmed ports and not container-only ports" bash -c 'l=$(grep "attributed to Shanilo:" "$1"); [[ "$l" == *4100* && "$l" == *8081* && "$l" != *27018* && "$l" != *3000* ]]' _ "$RICH"
ok D "cron.d referencing Shanilo => SHANILO_CONFIRMED, content not printed" contains "$RICH" '\[SHANILO_CONFIRMED *\] /etc/cron\.d/job-shanilo.*content not printed'
ok D "cron.d referencing /opt/storefront => CARPET" contains "$RICH" '\[CARPET *\] /etc/cron\.d/job-carpet.*content not printed'
ok D "package-owned cron.d file => SHARED" contains "$RICH" '\[SHARED *\] /etc/cron\.d/job-package.*pkgcron'
ok D "cron.d file without evidence => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] /etc/cron\.d/job-unknown'
ok D "crontab of Shanilo => SHANILO_CONFIRMED, no content" contains "$RICH" '\[SHANILO_CONFIRMED *\] crontab:shanilo.*content not printed'
ok D "crontab of carpetadmin => CARPET" contains "$RICH" '\[CARPET *\] crontab:carpetadmin'
ok D "crontab of another user => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] crontab:someoneelse'
ok D "nginx vhost proxying a confirmed Shanilo port => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] nginx:app-a'
ok D "nginx vhost NAMED shanilo with Carpet markers => CARPET" contains "$RICH" '\[CARPET *\] nginx:shanilo-named-but-carpet'
ok D "nginx vhost referencing both workloads => SHARED" contains "$RICH" '\[SHARED *\] nginx:both'
ok D "nginx vhost with no evidence => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] nginx:mystery'
ok D "package-owned nginx file => SHARED" contains "$RICH" '\[SHARED *\] nginx:default.*nginx-common'
ok D "nginx vhost proxying a container-mongod port is not attributed to Shanilo" contains "$RICH" '\[UNKNOWN *\] nginx:container-mongo-port'
ok D "Shanilo home directory => SHANILO_CONFIRMED by owner" contains "$RICH" '\[SHANILO_CONFIRMED *\] /home/shanilo'
ok D "carpetadmin home directory => CARPET by owner" contains "$RICH" '\[CARPET *\] /home/carpetadmin'
ok D "/opt/storefront => CARPET" contains "$RICH" '\[CARPET *\] /opt/storefront'
ok D "other /opt directory => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] /opt/stray'
ok D "Shanilo home entries and Shanilo-owned outside paths are listed by name only" bash -c 'grep -q "top-level entries in Shanilo home" "$1" && grep -q "/var/tmp/shanilo-leftover" "$1"' _ "$RICH"
ok D "image in Carpet registry namespace => CARPET, others UNKNOWN" bash -c 'grep -qE "\[CARPET *\] image:ghcr\.io/mohamadpersboy/storefront:test" "$1" && grep -qE "\[UNKNOWN *\] image:busybox:latest" "$1"' _ "$RICH"
ok D "named Docker volume with Compose label stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] volume:vol-mongo'
ok D "stray volume => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] volume:stray'
ok D "network with Compose label stays UNKNOWN; bridge => SHARED" bash -c 'grep -qE "\[UNKNOWN *\] network:storefront_db" "$1" && grep -qE "\[SHARED *\] network:bridge" "$1"' _ "$RICH"
ok D "summary printed with counts" contains "$RICH" 'SHANILO_CONFIRMED: [0-9]+'
ok D "Shanilo identity block (uid, linger, key count without contents)" bash -c 'grep -q "Shanilo uid=1002" "$1" && grep -q "linger: ON" "$1" && grep -q "authorized_keys: 1 key(s), contents not printed" "$1"' _ "$RICH"

# ---------------------------------------------------------------- F. Docker evidence policy
ok F "name alone (storefront-pretender) stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] container:storefront-pretender'
ok F "Carpet image plus Carpet bind mount => CARPET" contains "$RICH" '\[CARPET *\] container:carpet-image-mount'
ok F "Compose project + working_dir alone is insufficient" contains "$RICH" '\[UNKNOWN *\] container:compose-only'
ok F "Compose project + working_dir + Carpet bind mount => CARPET (working_dir label mid-map)" contains "$RICH" '\[CARPET *\] container:compose-and-mount'
ok F "official Mongo image + named volume + Compose label stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] container:mongo-db'
ok F "container merely NAMED shanilo-* (no evidence) => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] container:shanilo-lookalike'
ok F "foreign container => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] container:other-app'
ok F "container with bind mount under Shanilo home => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] container:shanilo-app'
ok F "container with Compose working_dir under Shanilo home + project label => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] container:shanilo-compose'
ok F "Carpet and Shanilo evidence together => UNKNOWN (conflict)" contains "$RICH" '\[UNKNOWN *\] container:conflict-box.*conflicting'
ok F "bind mount with .. traversal is not evidence" contains "$RICH" '\[UNKNOWN *\] container:dotdot-box'
ok F "look-alike working_dir (/opt/storefront-evil) is not evidence" contains "$RICH" '\[UNKNOWN *\] container:lookalike-box'
ok F "volume-type mount below /opt/storefront is not evidence" contains "$RICH" '\[UNKNOWN *\] container:volume-type-mount'
ok F "container with secret-looking label still classified by evidence only" contains "$RICH" '\[CARPET *\] container:label-secret'
RICH_REV="$W/out/report-reverse.txt"
LABEL_ORDER=reverse TMPDIR="$W/tmp" timeout 120 env AUDIT_OUT="$RICH_REV" "$RUNA" >/dev/null 2>&1; sleep 1
ok F "label order does not change any container verdict" bash -c 'diff <(grep -E "\] container:" "$1" | sed "s/ — .*//") <(grep -E "\] container:" "$2" | sed "s/ — .*//") >/dev/null' _ "$RICH" "$RICH_REV"
ok F "docker-proxy published port maps to Carpet container => CARPET" contains "$RICH" '\[CARPET *\] tcp/0\.0\.0\.0:3000/docker-proxy.*published by container carpet-image-mount'
ok F "docker-proxy published port maps to Shanilo container => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] tcp/0\.0\.0\.0:8081/docker-proxy.*published by container shanilo-app'
ok F "docker-proxy without container mapping stays UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/0\.0\.0\.0:9999/docker-proxy'

# ---------------------------------------------------------------- E. host vs container mongod, cgroup v2 / cgroupfs
ok E "process in Carpet container (cgroup v2, docker-<id>.scope) => CARPET via container verdict" contains "$RICH" '\[CARPET *\] pid=505:node.*inside container compose-and-mount'
ok E "mongod in an UNKNOWN container (cgroup v2) stays UNKNOWN, host config not applied" contains "$RICH" '\[UNKNOWN *\] pid=504:mongod.*inside container mongo-db'
ok E "process in cgroupfs-style /docker/<id> of foreign container => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] pid=507:busybox.*inside container other-app'
ok E "host mongod (no container cgroup) + matching conf => SHANILO_CONFIRMED" contains "$RICH" '\[SHANILO_CONFIRMED *\] pid=502:mongod'
ok E "listening socket of Carpet container follows container verdict" contains "$RICH" '\[CARPET *\] tcp/0\.0\.0\.0:3001/node.*inside container compose-and-mount'
ok E "listening socket of UNKNOWN container (mongod) => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/0\.0\.0\.0:27018/mongod.*inside container mongo-db'
ok E "listening socket in cgroupfs foreign container => UNKNOWN" contains "$RICH" '\[UNKNOWN *\] tcp/0\.0\.0\.0:7000/busybox.*inside container other-app'
ok E "host mongod socket 27017 => SHANILO_CONFIRMED via conf" contains "$RICH" '\[SHANILO_CONFIRMED *\] tcp/127\.0\.0\.1:27017/mongod'
ok E "section 9 labels host vs container mongod" bash -c 'grep -qE "mongod pid=502 .*HOST process" "$1" && grep -qE "mongod pid=504 .*inside-container=mongo-db \(not host mongod\)" "$1"' _ "$RICH"
ok E "host-mongod:27017 item is SHANILO_CONFIRMED with the Shanilo conf" contains "$RICH" '\[SHANILO_CONFIRMED *\] host-mongod:27017'
ok E "mongod.service is classified by the same config proof" contains "$RICH" '\[SHANILO_CONFIRMED *\] mongod\.service'
ok E "/var/lib/mongodb directory is classified by the same config proof" contains "$RICH" '\[SHANILO_CONFIRMED *\] /var/lib/mongodb'
FX2="$W/fx-other"; FIXTURE_MONGOCONF=other bash "$FIXB" "$FX2" >/dev/null
R2="$W/out/report-other.txt"; env "PATH=$FX2/bin:$PATH" "AUDIT_ROOTFS=$FX2/root" AUDIT_OUT="$R2" bash "$S" --no-du >/dev/null 2>&1; sleep 1
ok E "host conf with another replica set => host mongod UNKNOWN, never SHANILO_CONFIRMED" bash -c 'grep -qE "\[UNKNOWN *\] pid=502:mongod" "$1" && grep -qE "\[UNKNOWN *\] host-mongod:27017" "$1" && ! grep -qE "\[SHANILO_CONFIRMED *\] pid=502:mongod" "$1"' _ "$R2"
ok E "mongod in container stays UNKNOWN when host conf differs" contains "$R2" '\[UNKNOWN *\] pid=504:mongod'
ok C "keyFile path canary also absent when the conf differs" notfixed "$R2" "ZZCANARY-KEYFILE-PATH"
FX3="$W/fx-noconf"; FIXTURE_MONGOCONF=none bash "$FIXB" "$FX3" >/dev/null
R3="$W/out/report-noconf.txt"; env "PATH=$FX3/bin:$PATH" "AUDIT_ROOTFS=$FX3/root" AUDIT_OUT="$R3" bash "$S" --no-du >/dev/null 2>&1; sleep 1
ok E "missing mongod.conf => UNKNOWN (no guess), report still complete" bash -c 'grep -qE "\[UNKNOWN *\] pid=502:mongod" "$1" && grep -q "11\. SUMMARY" "$1" && grep -q "readable=no" "$1"' _ "$R3"

# ---------------------------------------------------------------- B. report path and permission safety (all in test mode)
ok B "does not overwrite an existing report" bash -c '! AUDIT_OUT="$1" "$2" --no-du >/dev/null 2>&1' _ "$RICH" "$RUNA"
ln -s "$W/target" "$W/out/link"
ok B "refuses a dangling symlink as report (target not created)" bash -c '! AUDIT_OUT="$1" "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$3" ]]' _ "$W/out/link" "$RUNA" "$W/target"
echo KEEP > "$W/victim"; ln -s "$W/victim" "$W/out/victim-link"
ok B "refuses a symlink to an existing file (target untouched)" bash -c '! AUDIT_OUT="$1" "$2" --no-du >/dev/null 2>&1 && [[ "$(cat "$3")" == KEEP ]]' _ "$W/out/victim-link" "$RUNA" "$W/victim"
mkdir -p "$W/real-dir"; chmod 700 "$W/real-dir"; ln -s "$W/real-dir" "$W/dir-link"
ok B "refuses a symlinked report directory" bash -c '! AUDIT_OUT="$1/r.txt" "$2" --no-du >/dev/null 2>&1 && [[ -z "$(ls -A "$3")" ]]' _ "$W/dir-link" "$RUNA" "$W/real-dir"
mkdir -p "$W/open"; chmod 777 "$W/open"
ok B "refuses a group/world-writable report directory" bash -c '! AUDIT_OUT="$1/r.txt" "$2" --no-du >/dev/null 2>&1 && [[ -z "$(ls -A "$1")" ]]' _ "$W/open" "$RUNA"
ok B "refuses a relative AUDIT_OUT" bash -c '! (cd "$1" && AUDIT_OUT=rel.txt "$2" --no-du >/dev/null 2>&1) && [[ ! -e "$1/rel.txt" ]]' _ "$W" "$RUNA"
ok B "refuses a missing directory for AUDIT_OUT" bash -c '! AUDIT_OUT="$1/nodir/r.txt" "$2" --no-du >/dev/null 2>&1' _ "$W" "$RUNA"
ok B "refuses report in the repository (and creates nothing)" bash -c '! AUDIT_OUT="$1/x.txt" "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$1/x.txt" ]]' _ "$HERE" "$RUNA"
ok B "refuses to create a report directory inside the repository" bash -c '! AUDIT_DIR="$1/scripts/vps/_audit_tmp" "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$1/scripts/vps/_audit_tmp" ]]' _ "$HERE" "$RUNA"
mkdir -p "$W/gitrepo"; git init -q "$W/gitrepo" 2>/dev/null; chmod 700 "$W/gitrepo"
ok B "refuses a report directory inside another git repository" bash -c '! AUDIT_OUT="$1/r.txt" "$2" --no-du >/dev/null 2>&1 && [[ ! -e "$1/r.txt" ]]' _ "$W/gitrepo" "$RUNA"
if [[ "$(id -u)" == 0 ]]; then
  mkdir -p "$W/foreign"; chmod 700 "$W/foreign"; chown 12345 "$W/foreign" 2>/dev/null
  ok B "refuses a report directory owned by another user" bash -c '! AUDIT_OUT="$1/r.txt" "$2" --no-du >/dev/null 2>&1' _ "$W/foreign" "$RUNA"
else echo "skip foreign-owner directory test (needs root)"; fi
ok B "--print-report-path writes nothing and creates no directory" bash -c 'p=$(AUDIT_DIR="$1/newdir-print" "$2" --print-report-path) && [[ ! -e "$1/newdir-print" && "$p" == "$1/newdir-print/shanilo-audit-"* ]]' _ "$W" "$RUNA"
TMPDIR="$W/tmp" AUDIT_DIR="$W/fresh" "$RUNA" --no-du >/dev/null 2>&1; sleep 1
ok B "new report directory gets mode 700, report 600" bash -c '[[ "$(stat -c %a "$1")" == 700 && "$(stat -c %a "$1"/shanilo-audit-*.txt)" == 600 ]]' _ "$W/fresh"
mkdir -p "$W/exist755"; chmod 755 "$W/exist755"
TMPDIR="$W/tmp" AUDIT_DIR="$W/exist755" "$RUNA" --no-du >/dev/null 2>&1; sleep 1
ok B "existing 755 directory is accepted and its mode is NOT changed" bash -c '[[ "$(stat -c %a "$1")" == 755 ]] && ls "$1"/shanilo-audit-*.txt >/dev/null' _ "$W/exist755"
mkdir -p "$W/exist700"; chmod 700 "$W/exist700"
TMPDIR="$W/tmp" AUDIT_DIR="$W/exist700" "$RUNA" --no-du >/dev/null 2>&1; sleep 1
ok B "existing 700 directory stays 700 and report is 600" bash -c '[[ "$(stat -c %a "$1")" == 700 && "$(stat -c %a "$1"/shanilo-audit-*.txt)" == 600 ]]' _ "$W/exist700"
ok B "--help prints usage and creates nothing" bash -c 'AUDIT_DIR="$1/helpdir" "$2" --help | grep -q Usage && [[ ! -e "$1/helpdir" ]]' _ "$W" "$RUNA"
ok B "unknown option exits non-zero" bash -c '! "$1" --nope >/dev/null 2>&1' _ "$RUNA"
ok B "invalid user name exits non-zero" bash -c '! "$1" --shanilo-user "a;b" --print-report-path >/dev/null 2>&1' _ "$RUNA"
ok B "option without value exits non-zero" bash -c '! "$1" --carpet-user >/dev/null 2>&1' _ "$RUNA"

# ---------------------------------------------------------------- H. unprivileged run and missing tools
if [[ "$(id -u)" == 0 ]] && command -v setpriv >/dev/null 2>&1; then
  mkdir -p "$W/nbhome"; chown 65534:65534 "$W/nbhome"
  setpriv --reuid=65534 --regid=65534 --clear-groups env HOME="$W/nbhome" "PATH=$FX/bin:$PATH" "AUDIT_ROOTFS=$FX/root" FAKE_DOCKER_DENIED=1 timeout 120 bash "$S" --no-du >"$W/nb.out" 2>&1; sleep 1
  ok H "non-root run completes with notices; default report path is under HOME" bash -c 'grep -q "NOTE: not root" "$1/nb.out" && grep -q "NOTE: Docker unavailable" "$1/nb.out" && ls "$1"/nbhome/.local/state/vps-audit/shanilo-audit-*.txt >/dev/null' _ "$W"
  ok H "non-root report directory is 700 and report is 600" bash -c '[[ "$(stat -c %a "$1/nbhome/.local/state/vps-audit")" == 700 && "$(stat -c %a "$1"/nbhome/.local/state/vps-audit/*.txt)" == 600 ]]' _ "$W"
  ok H "non-root run with Docker denied does not classify containers" bash -c '! grep -q "\] container:" "$1/nb.out"' _ "$W"
else echo "skip non-root tests (need root + setpriv)"; fi
LF="$W/linkfarm"; mkdir -p "$LF"
for c in bash env dirname basename date realpath mktemp sed tee awk grep cut sort head tr readlink timeout rm mkdir chmod cat ls wc uniq sleep hostname uname touch tail git; do
  p="$(command -v "$c" 2>/dev/null)" && ln -sf "$p" "$LF/$c"
done
rm -f "$LF/git"  # also exercise the "git missing" path
for c in id getent stat find du nproc df swapon; do ln -sf "$FX/bin/$c" "$LF/$c"; done
ok H "run without docker/ss/systemctl/dpkg/ps/free/git completes" bash -c 'TMPDIR="$4" timeout 120 env "PATH=$1" "AUDIT_ROOTFS=$2/root" AUDIT_OUT="$3" "$1/bash" "$5" --no-du >/dev/null 2>&1' _ "$LF" "$FX" "$W/out/missing.txt" "$W/tmp" "$S"
ok H "missing-tools report says Docker is unavailable and still has a summary" bash -c 'grep -q "NOTE: Docker unavailable" "$1" && grep -q "11\. SUMMARY" "$1"' _ "$W/out/missing.txt"
ok H "missing-tools run still classifies file-based resources from the fixture" contains "$W/out/missing.txt" '\[SHANILO_CONFIRMED *\] /etc/cron\.d/job-shanilo'

# ---------------------------------------------------------------- M. mutation checks: break the script on purpose, the tests must notice
M="$W/mut/scripts/vps"; mkdir -p "$M"
SRC="$(<"$S")"
mutrun() { # name old new -> report path in $MUT_REPORT, or rc!=0 if the replacement did not apply
  local name="$1" old="$2" new="$3" c
  c="${SRC/"$old"/"$new"}"; [[ "$c" != "$SRC" ]] || return 1
  printf '%s\n' "$c" > "$M/$name.sh"; MUT_REPORT="$W/out/mut-$name.txt"; : > "$FX/logs/docker.log"
  TMPDIR="$W/tmp" timeout 120 env "PATH=$FX/bin:$PATH" "AUDIT_ROOTFS=$FX/root" AUDIT_OUT="$MUT_REPORT" bash "$M/$name.sh" --no-du >/dev/null 2>&1; sleep 1
}
mut_breaks() { # name old new  pattern-that-must-NOT-be-present-after-mutation (the healthy assertion)
  mutrun "$1" "$2" "$3" && ! grep -qE "$4" "$MUT_REPORT"
}
mut_leaks() { mutrun "$1" "$2" "$3" && grep -qE "$4" "$MUT_REPORT"; }
ok M "mutation: name-prefix rule => storefront-pretender no longer UNKNOWN" mut_breaks nameprefix '[[ "$image" == ghcr.io/mohamadpersboy/* ]] && image_signal=1' $'[[ "$image" == ghcr.io/mohamadpersboy/* ]] && image_signal=1\n    [[ "$name" == storefront* ]] && { image_signal=1; compose_signal=1; }' '\[UNKNOWN *\] container:storefront-pretender'
ok M "mutation: one signal is enough => compose-only no longer UNKNOWN" mut_breaks onesignal 'elif (( image_signal + compose_signal + mount_signal >= 2 )); then' 'elif (( image_signal + compose_signal + mount_signal >= 1 )); then' '\[UNKNOWN *\] container:compose-only'
ok M "mutation: conflict rule removed => conflict-box no longer UNKNOWN" mut_breaks conflict '&& (( shanilo_signal == 1 )); then' '&& (( shanilo_signal == 7 )); then' '\[UNKNOWN *\] container:conflict-box'
ok M "mutation: any mount type counts => volume-type-mount no longer UNKNOWN" mut_breaks anymount '{{if eq .Type "bind"}}' '{{if true}}' '\[UNKNOWN *\] container:volume-type-mount'
ok M "mutation: '..' guard removed => dotdot-box no longer UNKNOWN" mut_breaks dotdot '"$1" != *"/../"* && ' '' '\[UNKNOWN *\] container:dotdot-box'
ok M "mutation: prefix match without slash => lookalike-box no longer UNKNOWN" mut_breaks lookalike '[[ "$1" == "$2" || "$1" == "$2/"* ]]' '[[ "$1" == "$2" || "$1" == "$2"* ]]' '\[UNKNOWN *\] container:lookalike-box'
ok M "mutation: cgroup lookup broken => container process no longer CARPET" mut_breaks cgroup "grep -oE 'docker[-/][0-9a-f]{12}'" "grep -oE 'zzzz[-/][0-9a-f]{12}'" '\[CARPET *\] pid=505:node'
ok M "mutation: redaction removed => secret-looking name leaks" mut_leaks noredact 'exec > >(redact | tee -a "$OUT") 2>&1' 'exec > >(cat | tee -a "$OUT") 2>&1' 'svc-token=ZZCANARY-NAME'
ok M "mutation: Config.Env requested => leak canary reaches the shim log" mutrun envread "{{index .Config.Labels \"com.docker.compose.project\"}}|" "{{.Config.Env}}|" && grep -q 'Config.Env' "$FX/logs/docker.log"
ok M "mutation: whole Config.Labels map requested => the static label-access test catches it" bash -c 'c="$(<"$1")"; c="${c/"{{index .Config.Labels \"com.docker.compose.project\"}}|"/"{{.Config.Labels}}|"}"; [[ "$c" != "$(<"$1")" ]] && n=$(grep -vE "^[[:space:]]*#" <<<"$c" | grep -oE "(index +)?\.Config\.Labels( +\"[^\"]*\")?" | grep -vxE "index \.Config\.Labels \"com\.docker\.compose\.project(\.working_dir)?\"" | wc -l) && [[ "$n" -ge 1 ]]' _ "$S"
ok M "mutation: cron lookup bypasses AUDIT_ROOTFS => the xtrace host-path guard catches it" bash -c 'c="$(<"$1")"; c2="${c/"for f in \"\$R/etc/\$d\"/*; do"/"for f in \"/etc/\$d\"/*; do"}"; [[ "$c" != "$c2" ]] || exit 1; printf "%s\n" "$c2" > "$2/xt.sh"; exec 9>"$2/xt.log"; BASH_XTRACEFD=9 PS4="+ " env "PATH=$3/bin:$PATH" "AUDIT_ROOTFS=$3/root" AUDIT_OUT="$4/xt-report.txt" bash -x "$2/xt.sh" >/dev/null 2>&1; grep -E "^\++ (grep|awk|stat|du|ls|readlink|realpath|cat|cut|head|find|\[\[ -[defrL]|\[ -[defrL]) .*[ \"=]/(etc|home|opt|var|srv|proc|sys|root|usr|lib)/" "$2/xt.log" | grep -vE "^\++ (dpkg)|^\++ grep -qE? /opt/storefront " | grep -q .' _ "$S" "$M" "$FX" "$W/out"

echo
echo "---- per group ----"; for g in A B C D E F G H M; do echo "  $g: pass=${GP[$g]:-0} fail=${GF[$g]:-0}"; done
echo "passed=$PASS failed=$FAIL"
[[ "$FAIL" == 0 ]]
