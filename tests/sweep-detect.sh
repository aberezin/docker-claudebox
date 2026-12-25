#!/usr/bin/env bash
# Does a test file drive the Docker CLI or need the live API? (#168)
#
# Deliberately NOT in tests/common.sh and NOT in a tests/test_*.sh file:
#   - common.sh exits when neither CLAUDE_CODE_OAUTH_TOKEN nor ANTHROPIC_API_KEY
#     is set (common.sh:33), and a check about which tests need Docker must not
#     itself need a credential to run (Bear, #168 review).
#   - the pattern names the very tokens it looks for, so in a tests/test_*.sh
#     file it would match ITSELF while the caller asserts that no swept file
#     matches. Teaching a check to skip its own definition is the #155 trap, so
#     it lives outside the population being checked.
#
# WHAT COUNTS. Comments and quoted prose are removed first, then `docker` must
# appear as a bare word. Both halves are load-bearing and each was learned the
# hard way:
#   - counting prose passes the file that started #168, whose only `docker` is a
#     comment (Bear's note on step 2);
#   - anchoring `docker` to the start of a line or to ; & | ( — the first
#     version — read ZERO for every one of these, each of which runs Docker
#     (Bear's table): `if docker run x; then`, `! docker ps`,
#     `timeout 60 docker run x`, `DOCKER_HOST=x docker ps`, `xargs docker rm`.
# Stripping instead of anchoring gets both: the forms above keep their bare
# `docker`, while `echo "see docker build"` and a trailing `# docker compose up`
# lose theirs.
#
# A quoted span is KEPT when it contains a command substitution, because
# `out="$(docker ps)"` is a real invocation inside quotes (also Bear's table).
_sweep_strip() {
    awk '{
        line = $0
        # drop quoted spans that carry no command substitution
        while (match(line, /'"'"'[^'"'"']*'"'"'|"[^"]*"/)) {
            span = substr(line, RSTART, RLENGTH)
            if (span ~ /\$\(|`/) {
                # keep it, but step past so the loop terminates
                head = head substr(line, 1, RSTART + RLENGTH - 1)
                line = substr(line, RSTART + RLENGTH)
            } else {
                line = substr(line, 1, RSTART - 1) " " substr(line, RSTART + RLENGTH)
            }
        }
        line = head line; head = ""
        sub(/#.*/, "", line)        # what is left of a comment once quotes are gone
        print line
    }' "$1" 2>/dev/null
}

sweep_docker_hits() {
    _sweep_strip "$1" | grep -cE '(^|[^[:alnum:]_./-])docker[[:space:]]|start_container|CLAUDE_CODE_OAUTH_TOKEN|ANTHROPIC_API_KEY'
}

# A swept file may drive Docker if it says why, in the file, with a reason — the
# `# swallow-ok:` convention from #129 applied to the sweep. The exclusion list
# is about starting containers and calling the paid API; a plain `docker build`
# against the daemon setup() already provides is a different, bounded cost, and
# the stated reason is what keeps that judgement visible instead of implicit.
sweep_ok_reason() {
    sed -nE 's/^[[:space:]]*#[[:space:]]*sweep-ok:[[:space:]]*(.+)$/\1/p' "$1" | head -1
}
