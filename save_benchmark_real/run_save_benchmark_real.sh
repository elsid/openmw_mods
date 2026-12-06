#!/bin/bash -e
# Save benchmark on a real save: loads it with the content list and mods of an OpenMW config, then times saves to a new
# slot, like the save_benchmark mod does on generated state. The logs have the same SAVE_BENCHMARK lines, so
# save_benchmark/save_benchmark_report.py reports them.
#
# Usage: run_save_benchmark_real.sh LABEL=BINARY...
#   The first label is the baseline of the report.
# Environment:
#   SAVE         the save to load (required)
#   SIZE         the size label in the SAVE_BENCHMARK lines (real)
#   SAVES        timed saves after the warm-up save (20)
#   SPACING      seconds between saves (1.0)
#   SETTLE       seconds between the load and the first save (10)
#   ROUNDS       runs of every binary, in the given order and reversed in turn (2 when comparing, else 1)
#   OUTPUT       output directory (save_benchmark_real_output/<timestamp>)
#   REPORT       report script (save_benchmark_report.py of the save_benchmark mod)
#   CONFIG       config to snapshot (~/.config/openmw)
#   FAIL_WRITE   1: a directory in place of the slot's file and of its temporary file makes every save fail to
#                write, to check how a failed write is reported

HERE=$(dirname "$(realpath "${0}")")
SAVE="${SAVE:?the save to load}"
SIZE="${SIZE:-real}"
SAVES="${SAVES:-20}"
SPACING="${SPACING:-1.0}"
SETTLE="${SETTLE:-10}"
OUTPUT="${OUTPUT:-save_benchmark_real_output/$(date +%Y%m%d_%H%M%S)}"
OUTPUT=$(realpath -m "${OUTPUT:?}")
REPORT="${REPORT:-${HERE:?}/../save_benchmark/save_benchmark_report.py}"
CONFIG="${CONFIG:-${HOME:?}/.config/openmw}"
FAIL_WRITE="${FAIL_WRITE:-0}"
BINARIES=("${@}")
((${#BINARIES[@]} > 0))
if ((${#BINARIES[@]} > 1)); then
    ROUNDS="${ROUNDS:-2}"
else
    ROUNDS="${ROUNDS:-1}"
fi
test -f "${SAVE:?}"

mkdir -p "${OUTPUT:?}/base_config"
# One snapshot of the user's config for all runs of this output directory.
if [[ ! -f "${OUTPUT:?}/base_config/openmw.cfg" ]]; then
    cp "${CONFIG:?}/openmw.cfg" "${CONFIG:?}/settings.cfg" "${OUTPUT:?}/base_config/"
fi

export OPENMW_DEBUGINFOD=OFF
export SDL_VIDEODRIVER=x11

run() {
    local label="${1:?}"
    local binary="${2:?}"
    local run="${OUTPUT:?}/${label:?}"
    local layer="${run:?}/save"
    rm -rf "${run:?}"
    mkdir -p "${layer:?}/userdata/saves/benchmark" "${run:?}/config_data/scripts/save_benchmark_real"
    cp "${SAVE:?}" "${layer:?}/userdata/saves/benchmark/source.omwsave"
    if [[ "${FAIL_WRITE:?}" == 1 ]]; then
        mkdir -p "${layer:?}/userdata/saves/benchmark/save_benchmark_${SIZE:?}.omwsave"{,.tmp}
    fi
    cat > "${run:?}/config_data/scripts/save_benchmark_real/config.lua" << EOF
return {
    size = '${SIZE:?}',
    directory = 'benchmark',
    slot = 'source.omwsave',
    saves = ${SAVES:?},
    spacingSeconds = ${SPACING:?},
    settleSeconds = ${SETTLE:?},
}
EOF
    cat > "${layer:?}/openmw.cfg" << EOF
data="${HERE:?}/data"
data="${run:?}/config_data"
content=save_benchmark_real.omwscripts
EOF
    # Navmesh generation after the load would compete with the saves for the CPU, as in the example-suite benchmark.
    cat > "${layer:?}/settings.cfg" << EOF
[Video]
resolution x = 1280
resolution y = 720
window mode = 2
vsync mode = 0
framerate limit = 0

[Navigator]
enable = false
EOF
    local stamp
    stamp=$(date +%s)
    local status=0
    OPENMW_OSG_STATS_FILE="${run:?}/save.${stamp:?}.osg_stats.log" OPENMW_OSG_STATS_LIST=times \
        timeout -k 30s 30m "${binary:?}" \
        --replace config \
        --config "${OUTPUT:?}/base_config" \
        --config "${layer:?}" \
        --user-data "${layer:?}/userdata" \
        --no-sound \
        --no-grab \
        --random-seed 2284478882 \
        > "${run:?}/stdout.txt" 2>&1 || status=$?
    cp "${layer:?}/openmw.log" "${run:?}/save.${stamp:?}.log" 2> /dev/null || true
    echo "${label:?}: exit=${status} $(grep -c 'SAVE_BENCHMARK save ' "${run:?}/save.${stamp:?}.log" 2> /dev/null || echo 0) saves" \
        "$(grep -h -o 'SAVE_BENCHMARK error.*' "${run:?}/save.${stamp:?}.log" 2> /dev/null || true)"
    grep -q 'SAVE_BENCHMARK done' "${run:?}/save.${stamp:?}.log" 2> /dev/null
}

RUNS=()
FAILED=()
for ((round = 1; round <= ROUNDS; ++round)); do
    if ((round % 2 == 1)); then
        ORDER=("${BINARIES[@]}")
    else
        ORDER=()
        for ((i = ${#BINARIES[@]} - 1; i >= 0; --i)); do
            ORDER+=("${BINARIES[i]}")
        done
    fi
    for entry in "${ORDER[@]}"; do
        label="${entry%%=*}"
        if run "${label}_${round}" "${entry#*=}"; then
            RUNS+=("${label}=${OUTPUT}/${label}_${round}")
        else
            FAILED+=("${label}_${round}")
        fi
    done
done

# The report takes the first label as the baseline, so its runs go first.
FIRST="${BINARIES[0]%%=*}"
ORDERED=()
for run in "${RUNS[@]}"; do
    [[ "${run%%=*}" == "${FIRST}" ]] && ORDERED+=("${run}")
done
for run in "${RUNS[@]}"; do
    [[ "${run%%=*}" != "${FIRST}" ]] && ORDERED+=("${run}")
done

STATUS=0
if ((${#ORDERED[@]})); then
    python3 "${REPORT:?}" "${ORDERED[@]}" --json "${OUTPUT:?}/report.json" || STATUS=$?
fi
if ((${#FAILED[@]})); then
    echo "Failed runs: ${FAILED[*]}" >&2
    exit 1
fi
exit "${STATUS}"
