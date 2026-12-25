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
# KNOWN LIMITS, deliberate and listed so the next reader doesn't assume more
# than this does (Bear, #168 re-review). These read 0 and no test needs them
# today: `bash -c "docker run x"` (the invocation is inside a quoted span with no
# command substitution), `/usr/bin/docker run x` (a path, not a bare word) and a
# bare `docker` at the end of a line (nothing follows it).
#
# What a miss COSTS, stated correctly: nothing fails. setup() builds the test VM
# on every run, so a swept test that drives docker by one of these forms simply
# WORKS -- it runs in the sweep and passes, quietly spending the time and the live
# API calls the exclusion list exists to avoid. An earlier version of this comment
# claimed such a test "is still caught, loudly, by failing". That was false, and
# wrong in the same way a `# swallow-ok:` reason that isn't true is wrong (#168,
# corrected on #171). Nothing catches it but someone noticing the sweep got slower.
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
        # `(^|space)` before the #: a bare /#.*/ also cuts at ${#a}, so
        # `n=${#a}; docker run x` lost its invocation (Bear, #168 re-review).
        sub(/(^|[[:space:]])#.*/, "", line)
        print line
    }' "$1" 2>/dev/null
}

sweep_docker_hits() {
    # Two passes, because the two halves need different text. `docker` is matched
    # on the stripped line, so prose doesn't count. The API tokens are matched
    # with QUOTES INTACT: `-e "ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY"` is how
    # tests/test_api.sh:23 and tests/test_cron.sh:38 actually pass them, and
    # stripping quotes read 0 for exactly that form -- narrower than the anchored
    # version this replaced, which saw it (Bear caught this on re-review, with a
    # swept probe carrying `curl -H "x-api-key: $ANTHROPIC_API_KEY"`).
    { _sweep_strip "$1" | grep -E '(^|[^[:alnum:]_./-])docker[[:space:]]|start_container'
      grep -vE '^[[:space:]]*#' "$1" | grep -E 'CLAUDE_CODE_OAUTH_TOKEN|ANTHROPIC_API_KEY'
    } | wc -l | tr -d ' '
}

# A swept file may drive Docker if it says why, in the file, with a reason — the
# `# swallow-ok:` convention from #129 applied to the sweep. The exclusion list
# is about starting containers and calling the paid API; a plain `docker build`
# against the daemon setup() already provides is a different, bounded cost, and
# the stated reason is what keeps that judgement visible instead of implicit.
sweep_ok_reason() {
    sed -nE 's/^[[:space:]]*#[[:space:]]*sweep-ok:[[:space:]]*(.+)$/\1/p' "$1" | head -1
}
