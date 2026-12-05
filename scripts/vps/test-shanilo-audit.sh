#!/usr/bin/env bash
# Tests for shanilo-audit.sh (local only; nothing real is touched). Planted secrets must never reach stdout or the report; no mutating
# command exists in the script; classification needs evidence; host mongod vs Docker mongod are told apart; report path is safe.
# Uses PATH shims for system commands and AUDIT_ROOTFS for file lookups.   Usage: bash scripts/vps/test-shanilo-audit.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; S="$HERE/scripts/vps/shanilo-audit.sh"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; PASS=0; FAIL=0; declare -A GP=() GF=()
ok() { # group name cmd
  if eval "$3"; then PASS=$((PASS+1)); GP[$1]=$(( ${GP[$1]:-0}+1 )); echo "ok   [$1] $2"; else FAIL=$((FAIL+1)); GF[$1]=$(( ${GF[$1]:-0}+1 )); GP[$1]=${GP[$1]:-0}; echo "FAIL [$1] $2"; fi; }
# ---------- A. static
BAD='(^|[;&|( ]|\$\()(rm|rmdir|mv|kill|pkill|killall|chmod -R|chown|truncate|dd|mkfs|iptables|ufw|sysctl|userdel|deluser|mongosh|mongo|mongodump|mongorestore|curl|wget|ssh|scp|apt|apt-get|dpkg -[ir]|docker (rm|rmi|stop|kill|prune|system prune|volume rm|network rm|run|exec|compose|pull|start|restart))[ ;|)]'
ok A "no forbidden command in script" "! grep -nE '$BAD' <(grep -vE '^\s*#' '$S' | sed -E 's/\"[^\"]*\"//g') >/dev/null"
ok A "no systemctl mutating verb" "! grep -E 'systemctl +(stop|start|restart|disable|enable|mask|kill|daemon-reload|reload)' '$S' >/dev/null"
ok A "never cats .env, never asks ps for args, never reads cmdline/environ/Config/Env" "! grep -vE '^\\s*#' '$S' | grep -E 'cat +[^ ]*\\.env|ps [^|]*(args|cmd|command)|/proc/[^ ]*cmdline|/proc/[^ ]*environ|docker inspect[^|]*(Config|Env)' >/dev/null"
ok A "bash -n syntax" "bash -n '$S'"
ok A "shellcheck -S warning (script and test)" "{ ! command -v shellcheck >/dev/null || shellcheck -S warning '$S' '$0'; }"
ok A "no SSH/remote command and no connection to mongo in script" "! grep -vE '^\\s*#' '$S' | grep -E '(^|[ ;|])(ssh|scp|nc|telnet|mongosh|mongo|mongodump)( |\$)|mongodb://|/dev/tcp' >/dev/null"
# ---------- fake world
R="$W/root"; mkdir -p "$R"/{etc/cron.d,etc/nginx/sites-enabled,home/shanilo/app,home/shanilo/.ssh,home/carpetadmin,opt/storefront,var/lib/mongodb,var/spool/cron/crontabs,var/lib/systemd/linger,proc/504,proc/505}
SECRET="SUPERSECRET-9f3a"; URI="mongodb://admin:${SECRET}@10.0.0.5:27017/db"
echo "MONGODB_URI=$URI" > "$R/home/shanilo/app/.env"; echo "ssh-ed25519 AAAA${SECRET} k" > "$R/home/shanilo/.ssh/authorized_keys"
printf '0 * * * * shanilo /home/shanilo/run.sh --token %s\n' "$SECRET" > "$R/etc/cron.d/myjob"
printf '0 3 * * * curl -H "Authorization: Bearer %s0123456789" https://x\n' "$SECRET" > "$R/var/spool/cron/crontabs/shanilo"
printf 'server { server_name shanilo.example; location / { proxy_pass http://127.0.0.1:4100; } # %s\n}\n' "$SECRET" > "$R/etc/nginx/sites-enabled/app-a"
printf 'server { server_name saghatchi.ir; location / { proxy_pass http://127.0.0.1:3000; } }\n' > "$R/etc/nginx/sites-enabled/shanilo-named-but-carpet"
printf 'server { server_name other; location / { proxy_pass http://127.0.0.1:9999; } }\n' > "$R/etc/nginx/sites-enabled/mystery"
printf 'storage:\n  dbPath: /var/lib/mongodb\nreplication:\n  replSetName: shaniloTestRS\nnet:\n  port: 27017\n  bindIp: 127.0.0.1\nsecurity:\n  keyFile: /root/%s\n' "$SECRET" > "$R/etc/mongod.conf"
CID1="aaaaaaaaaaaa1111111111111111111111111111111111111111111111111111"; CID2="bbbbbbbbbbbb2222222222222222222222222222222222222222222222222222"
echo "0::/system.slice/docker-$CID1.scope" > "$R/proc/504/cgroup"      # mongod inside container storefront-mongo (cgroup v2, systemd driver)
echo "12:memory:/docker/$CID2" > "$R/proc/505/cgroup"                   # node inside container other-app (cgroupfs driver)
B="$W/bin"; mkdir -p "$B"
mk() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$B/$1"; chmod +x "$B/$1"; }
mk id 'case "$1" in -u) [ "$2" = shanilo ] && echo 1002 || echo 0;; -nG) echo shanilo;; *) /usr/bin/id "$@";; esac'
mk getent 'echo "shanilo:x:1002:1002::/home/shanilo:/bin/bash"'
mk stat 'if [ "$1" = -c ] && [ "$2" = %U ]; then case "$3" in */home/shanilo*) echo shanilo;; */home/carpetadmin*) echo carpetadmin;; *) /usr/bin/stat "$@";; esac; else /usr/bin/stat "$@"; fi'
mk ps 'a="$*"; case "$a" in *"-o comm="*) case "$a" in *"-p 502"*|*"-p 504"*) echo mongod;; *"-p 506"*) echo docker-proxy;; *) echo other;; esac; exit 0;; esac
case "$a" in *args*|*cmd*|*command*) echo "LEAK node server.js --password=PSWDLEAK";; esac
case "$a" in *"-p 501"*) echo shanilo;; *"-p 502"*) echo mongodb;; *"-p 503"*|*"-p 506"*) echo root;; *"-p 504"*|*"-p 505"*) echo 999;;
 *"-C mongod"*) echo "502 mongodb 223000 1.2 05:00:00 40"; echo "504 999 400000 2.0 03:00:00 55";;
 *"user:20=,rss=,pcpu="*) echo "shanilo 5000 0.1"; echo "root 9000 0.2";;
 *--sort*) echo "501 shanilo node 90000 1.0 11"; echo "502 mongodb mongod 223000 1.2 40"; echo "503 root weirdd 8000 0.0 2"; echo "504 999 mongod 400000 2.0 55"; echo "505 999 node 70000 0.5 9"; echo "506 root docker-proxy 3000 0.0 4";;
 *"pid=,user:20=,comm="*) echo "501 shanilo node 90000 1.0 11";; esac'
mk ss 'case "$*" in *established*) echo "ESTAB 0 0 127.0.0.1:27017 127.0.0.1:5555 users:((\"node\",pid=501,fd=9))";;
 *) P="tcp"; case "$*" in *-tlnpH*) P="";; esac
 echo "$P LISTEN 0 511 127.0.0.1:4100 0.0.0.0:* users:((\"node\",pid=501,fd=19))"; echo "$P LISTEN 0 511 127.0.0.1:27017 0.0.0.0:* users:((\"mongod\",pid=502,fd=11))"
 echo "$P LISTEN 0 511 0.0.0.0:9999 0.0.0.0:* users:((\"weirdd\",pid=503,fd=3))"; echo "$P LISTEN 0 511 0.0.0.0:27018 0.0.0.0:* users:((\"mongod\",pid=504,fd=7))"
 echo "$P LISTEN 0 511 127.0.0.1:3000 0.0.0.0:* users:((\"docker-proxy\",pid=506,fd=4))";; esac'
mk systemctl 'case "$1" in list-units) echo "shanilo-app.service loaded active running x"; echo "weird.service loaded active running y"; echo "mongod.service loaded active running m";;
 list-unit-files) echo "ssh.service enabled enabled";; list-timers) echo "Mon x y z w mytimer.timer weird.service";; show) u="$2"; case "$u" in shanilo-app.service) echo User=shanilo;; *) echo User=;; esac; echo FragmentPath=/etc/systemd/system/$u;;
 is-active) echo active;; is-enabled) echo enabled;; --failed) ;; esac'
mk dpkg 'case "$2" in *ssh.service*|*sites-enabled/default*) echo "openssh-server: $2";; *) exit 1;; esac'
mk docker 'case "$*" in info) exit 0;;
 *Config*|*Env*) echo "DOCKERENV_LEAK=SUPERSECRET-9f3a";;
 *"ps -a --no-trunc"*) echo "'"$CID1"' storefront-mongo"; echo "'"$CID2"' other-app";;
 "ps --format"*) echo "storefront-app 127.0.0.1:3000->3000/tcp";;
 *"ps -a --format"*) echo "aaaaaaaaaaaa|storefront-mongo|mongo:8.0.4|Up 3 hours"; echo "bbbbbbbbbbbb|other-app|busybox|Up 1 hour"; echo "cccccccccccc|box-a|alpine|Up 1 hour"; echo "dddddddddddd|shanilo-lookalike|busybox|Up 1 hour";;
 inspect*) case "$*" in *cccccccccccc*) echo "/home/shanilo/data ";; *) echo "/var/lib/docker/volumes/x ";; esac;;
 images*) echo "ghcr.io/mohamadpersboy/storefront:abc 105MB"; echo "mongo:8.0.4 900MB"; echo "busybox:latest 4MB";;
 "volume ls"*) echo "storefront_mongo_data|com.docker.compose.project=storefront-mongo,x=y"; echo "stray|";;
 "network ls"*) echo "bridge|"; echo "storefront_db|com.docker.compose.project=storefront-mongo"; echo "weird|";;
 "system df"*) echo "TYPE TOTAL"; echo "Images 3";; stats*) echo "storefront-mongo mem=1GiB cpu=2%";; esac'
mk du 'echo "1024 $3"'; mk free 'echo "Mem: 9700 1000 8000"'; mk swapon 'echo "/swap 4G"'; mk df 'echo "/dev/sda 89G 15G 74G"'
mk find 'echo /var/tmp/shanilo-leftover'
mk readlink 'echo /usr/bin/x'; mk realpath '[ -e "${@: -1}" ] && echo "${@: -1}" || exit 1'
snap() { (cd "$R" && find . -type f -exec sha256sum {} + | sort; find . | sort) | sha256sum; }
BEFORE="$(snap)"
OUT="$W/out/rep.txt"; mkdir -p "$W/out"; chmod 700 "$W/out"
PATH="$B:$PATH" AUDIT_ROOTFS="$R" AUDIT_OUT="$OUT" bash "$S" > "$W/stdout.txt" 2>&1; rc=$?
sleep 1
# ---------- B. run basics + report path safety
ok B "script exits 0" "[ $rc = 0 ]"
ok B "report mode is 600" "[ \"\$(stat -c %a '$OUT')\" = 600 ]"
ok B "fake root tree unchanged (read-only)" "[ '$BEFORE' = \"\$(snap)\" ]"
ok B "report equals what was printed" "[ \$(grep -c 'SHANILO_CONFIRMED' '$OUT') = \$(grep -c 'SHANILO_CONFIRMED' '$W/stdout.txt') ]"
ok B "refuses to overwrite an existing report" "! PATH='$B:$PATH' AUDIT_ROOTFS='$R' AUDIT_OUT='$OUT' bash '$S' >/dev/null 2>&1"
ok B "refuses a dir inside the repo (writes nothing)" "! AUDIT_OUT='$HERE/x.txt' bash '$S' >/dev/null 2>&1 && [ ! -e '$HERE/x.txt' ] && [ ! -e /x.txt ]"
ln -s "$W/victim.txt" "$W/out/link.txt"
ok B "refuses a symlink as report (target not created)" "! PATH='$B:$PATH' AUDIT_OUT='$W/out/link.txt' bash '$S' >/dev/null 2>&1 && [ ! -e '$W/victim.txt' ]"
mkdir -p "$W/open"; chmod 777 "$W/open"
ok B "refuses a group/world-writable report dir" "! PATH='$B:$PATH' AUDIT_DIR='$W/open' bash '$S' >/dev/null 2>&1 && [ -z \"\$(ls -A '$W/open')\" ]"
ok B "refuses a relative AUDIT_OUT" "! (cd '$W' && PATH='$B:$PATH' AUDIT_OUT=rel.txt bash '$S' >/dev/null 2>&1) && [ ! -e '$W/rel.txt' ]"
ok B "refuses a missing directory for AUDIT_OUT" "! PATH='$B:$PATH' AUDIT_OUT='$W/nodir/r.txt' bash '$S' >/dev/null 2>&1"
ok B "--print-report-path writes nothing and creates no dir" "p=\$(AUDIT_DIR='$W/newdir' bash '$S' --print-report-path) && [ ! -e '$W/newdir' ] && case \"\$p\" in '$W/newdir/shanilo-audit-'*) true;; *) false;; esac"
PATH="$B:$PATH" AUDIT_ROOTFS="$R" AUDIT_DIR="$W/newdir" bash "$S" --no-du >/dev/null 2>&1; NF="$(ls "$W"/newdir/shanilo-audit-*.txt 2>/dev/null | head -1)"
ok B "default dir is created 0700, report 0600" "[ \"\$(stat -c %a '$W/newdir')\" = 700 ] && [ \"\$(stat -c %a \"$NF\")\" = 600 ]"
ok B "--help works; unknown option / bad user name exit 1" "bash '$S' --help >/dev/null && ! bash '$S' --nope >/dev/null 2>&1 && ! bash '$S' --shanilo-user 'a;b' >/dev/null 2>&1"
# ---------- C. no secret disclosure
for t in "$SECRET" PSWDLEAK DOCKERENV_LEAK "admin:" "AAAA" "Bearer" "proxy_pass" "server_name" "run.sh" "MONGODB_URI" "keyFile" "10.0.0.5"; do
  ok C "'$t' absent from stdout and report" "! grep -qF -- '$t' '$W/stdout.txt' && ! grep -qF -- '$t' '$OUT'"; done
ok C "redaction net masks URI credentials/tokens/bearer in any output (unit test of the filter)" "f=\$(sed -n '/^redact() {/,/^  -e .s#(Bearer/p' '$S'); out=\$(bash -c \"\$f; printf 'mongodb://u:pw1@h/db token=abc123 Bearer abcdefghijkl\\n' | redact\"); ! grep -qE 'pw1|abc123|abcdefghijkl' <<<\"\$out\""
# ---------- D. classification evidence
has() { grep -E "$1" "$OUT" >/dev/null; }
ok D "unit with User=shanilo => CONFIRMED"                 "has '\[SHANILO_CONFIRMED *\] shanilo-app.service'"
ok D "unit with no evidence => UNKNOWN"                    "has '\[UNKNOWN *\] weird.service'"
ok D "package-owned unit => SHARED"                        "has '\[SHARED *\] ssh.service'"
ok D "process owned by shanilo => CONFIRMED"               "has '\[SHANILO_CONFIRMED *\] pid=501:node'"
ok D "unknown process => UNKNOWN"                          "has '\[UNKNOWN *\] pid=503:weirdd'"
ok D "port of shanilo process => CONFIRMED"                "has '\[SHANILO_CONFIRMED *\] tcp/127.0.0.1:4100/node'"
ok D "port of unknown process => UNKNOWN"                  "has '\[UNKNOWN *\] tcp/0.0.0.0:9999/weirdd'"
ok D "cron.d referencing shanilo => CONFIRMED, no content" "has '\[SHANILO_CONFIRMED *\] /etc/cron.d/myjob.*content not printed'"
ok D "crontab of shanilo => CONFIRMED, no content"         "has '\[SHANILO_CONFIRMED *\] crontab:shanilo'"
ok D "nginx vhost proxying a shanilo port => CONFIRMED"    "has '\[SHANILO_CONFIRMED *\] nginx:app-a'"
ok D "nginx vhost NAMED shanilo with Carpet markers => CARPET" "has '\[CARPET *\] nginx:shanilo-named-but-carpet'"
ok D "nginx vhost with no evidence => UNKNOWN"             "has '\[UNKNOWN *\] nginx:mystery'"
ok D "shanilo home dir => CONFIRMED by owner"              "has '\[SHANILO_CONFIRMED *\] /home/shanilo'"
ok D "/opt/storefront => CARPET"                           "has '\[CARPET *\] /opt/storefront'"
ok D "container with a bind mount under shanilo home => CONFIRMED" "has '\[SHANILO_CONFIRMED *\] container:box-a'"
ok D "container merely NAMED shanilo-* => UNKNOWN"         "has '\[UNKNOWN *\] container:shanilo-lookalike'"
ok D "storefront-* container => CARPET"                    "has '\[CARPET *\] container:storefront-mongo'"
ok D "foreign container => UNKNOWN"                        "has '\[UNKNOWN *\] container:other-app'"
ok D "Carpet image CARPET, others UNKNOWN"                 "has '\[CARPET *\] image:ghcr.io/mohamadpersboy/storefront:abc' && has '\[UNKNOWN *\] image:busybox:latest'"
ok D "volumes: storefront CARPET, stray UNKNOWN"           "has '\[CARPET *\] volume:storefront_mongo_data' && has '\[UNKNOWN *\] volume:stray'"
ok D "networks: bridge SHARED, storefront_db CARPET, other UNKNOWN" "has '\[SHARED *\] network:bridge' && has '\[CARPET *\] network:storefront_db' && has '\[UNKNOWN *\] network:weird'"
ok D "docker-proxy on 3000 published by storefront-app => CARPET" "has '\[CARPET *\] tcp/127.0.0.1:3000/docker-proxy'"
ok D "summary printed"                                     "has 'SHANILO_CONFIRMED: [0-9]+'"
# ---------- E. host mongod vs Docker mongod
ok E "HOST mongod (pid 502, no container cgroup) + matching conf => CONFIRMED" "has '\[SHANILO_CONFIRMED *\] pid=502:mongod'"
ok E "DOCKER mongod (pid 504, cgroup v2 docker-<id>.scope) => CARPET, not judged by host conf" "has '\[CARPET *\] pid=504:mongod.*inside container storefront-mongo'"
ok E "process in cgroupfs-style /docker/<id> of foreign container => UNKNOWN" "has '\[UNKNOWN *\] pid=505:node.*inside container other-app'"
ok E "socket of container mongod (27018) => CARPET" "has '\[CARPET *\] tcp/0.0.0.0:27018/mongod.*inside container storefront-mongo'"
ok E "host mongod socket 27017 => CONFIRMED via conf" "has '\[SHANILO_CONFIRMED *\] tcp/127.0.0.1:27017/mongod'"
ok E "section 9 labels host vs container mongod" "has 'pid=502 .*HOST process' && has 'pid=504 .*inside container storefront-mongo.*NOT the host mongod'"
ok E "container mongod port is not offered to the nginx check" "has 'old mongod \\(used for the nginx check\\): 27017\\|4100$'"
sed 's/shaniloTestRS/rs0/' "$R/etc/mongod.conf" > "$R/etc/mongod.conf.new" && mv "$R/etc/mongod.conf.new" "$R/etc/mongod.conf"
OUT2="$W/out/rep2.txt"; PATH="$B:$PATH" AUDIT_ROOTFS="$R" AUDIT_OUT="$OUT2" bash "$S" >/dev/null 2>&1; sleep 1
has2() { grep -E "$1" "$OUT2" >/dev/null; }
ok E "host-mongod:27017 item is CONFIRMED with the Shanilo conf" "has '\[SHANILO_CONFIRMED *\] host-mongod:27017'"
ok E "host conf with rs0 (not Shanilo's name) => host mongod UNKNOWN, never CONFIRMED" "has2 '\[UNKNOWN *\] pid=502:mongod' && has2 '\[UNKNOWN *\] host-mongod:27017' && ! has2 '\[SHANILO_CONFIRMED *\] pid=502:mongod'"
ok E "docker mongod stays CARPET when host conf differs" "has2 '\[CARPET *\] pid=504:mongod'"
rm -f "$R/etc/mongod.conf"; OUT3="$W/out/rep3.txt"; PATH="$B:$PATH" AUDIT_ROOTFS="$R" AUDIT_OUT="$OUT3" bash "$S" >/dev/null 2>&1; sleep 1
ok E "missing mongod.conf => UNKNOWN (no guess), report still complete" "grep -E '\[UNKNOWN *\] pid=502:mongod' '$OUT3' >/dev/null && grep -q '11. SUMMARY' '$OUT3'"
[ -n "${KEEPDIR:-}" ] && cp "$OUT" "$OUT2" "$OUT3" "$KEEPDIR"/ 2>/dev/null; echo; echo "---- per group ----"; for g in A B C D E; do echo "  $g: pass=${GP[$g]:-0} fail=${GF[$g]:-0}"; done
echo "passed=$PASS failed=$FAIL"; [ "$FAIL" = 0 ]
