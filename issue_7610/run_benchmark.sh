#!/bin/bash -e
# Benchmark for https://gitlab.com/OpenMW/openmw/-/work_items/7610 (ObjectPaging::blacklistObject scans the whole
# object paging cache) and its fix MR !5665. Runs the scenario of this mod (travel -> still -> blacklist) on Morrowind,
# Tribunal and Bloodmoon in a separate configuration, checks that the run is valid and records the machine state.
#
# Usage: run_benchmark.sh <name> <openmw dir> <variant> [label]
#   <name>        name of the measured build, a directory level of the output (e.g. base, change)
#   <openmw dir>  directory with the openmw binary and its resources
#   <variant>     settings variant:
#                 vd25_e600     viewing distance 20480 (2.5 cells), distant terrain, cache expiry delay 600 s: nothing
#                               expires during a run, the cache only grows (the issue's "increase cache expiry delay")
#                 vd25          same with the default cache expiry delay (5 s)
#                 default_e600  default viewing distance (7168) without distant terrain, cache expiry delay 600 s
#   [label]       run label, default: timestamp. Labels starting with "smoke" skip the busy and cool-down checks and
#                 are always marked invalid
# Environment:
#   OPENMW_CFG   openmw.cfg with the Morrowind data directories, fallback-archive and fallback values, such as the one
#                the OpenMW wizard writes (default: ${XDG_CONFIG_HOME:-~/.config}/openmw/openmw.cfg). Its content and
#                groundcover lines are replaced by Morrowind.esm, Tribunal.esm and Bloodmoon.esm
#   OUTPUT       output directory (default: issue_7610_output in the current directory)
#   STATS        OPENMW_OSG_STATS_LIST value (default: frame_rate;engine); empty string disables stats collection
#   PERF         if 1, run openmw under perf record (cycles:u and --user-callchains: perf_event_paranoid=2 refuses
#                kernel samples and kernel callchains; all threads, PERF_FREQ Hz, default 299), recording only during
#                the travel phase (perf_travel.data) and the blacklist phase (perf_blacklist.data).
#                PERF_CALL_GRAPH: perf --call-graph mode, default lbr (32 innermost frames, enough for everything under
#                blacklistObject; dwarf,16384 truncated the main thread's stacks after a few frames)
#                perf perturbs frame times: analyse timings only from PERF=0 runs
#   STEP         cells between travel stops (default 1: 91 stops, ~6.8k cached chunks at the end; 2: 47 stops, ~4.6k;
#                an 8-cell viewing distance does not grow the cache), STOP_FRAMES frames per stop (default 60)
#   STILL_FRAMES frames of the still phase (default 1000)
#   PERIOD BATCH BATCHES  blacklist phase: every PERIOD frames setScale on BATCH new statics, BATCHES times
#                (default 20 10 100)
#   Z YAW PITCH  player height and view (default 6000, 0 = north, 0.3 down)
#   MALLOC       allocator preloaded into openmw only (e.g. /usr/lib/libmimalloc.so.3; default: empty = glibc malloc);
#                checked in /proc/<pid>/maps, a run that asked for it but did not get it is invalid
#   COOL_CPU COOL_GPU COOL_MAX_S  measured runs wait until the CPU package is below COOL_CPU (default 60) and the GPU
#                below COOL_GPU (default 55) degrees, at most COOL_MAX_S (default 600) seconds; temperatures come from
#                lm_sensors and nvidia-smi when they are installed
#
# Writes only under OUTPUT/<name>/<variant>/<label>/ and OUTPUT/<name>/user_data. analyze.py reads the results.

MOD=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
NAME="${1:?name}"
BUILD=$(realpath "${2:?openmw dir}")
VARIANT="${3:?variant}"
LABEL="${4:-$(date +%Y-%m-%dT%H-%M-%S)}"
OPENMW_CFG="${OPENMW_CFG:-${XDG_CONFIG_HOME:-${HOME:?}/.config}/openmw/openmw.cfg}"
OUTPUT=$(realpath "${OUTPUT:-issue_7610_output}")
ROOT="${OUTPUT:?}/${NAME:?}"
RUN="${ROOT:?}/${VARIANT:?}/${LABEL:?}"
USER_DATA="${ROOT:?}/user_data"
STATS="${STATS-frame_rate;engine}"
PERF="${PERF:-0}"
PERF_FREQ="${PERF_FREQ:-299}"
PERF_CALL_GRAPH="${PERF_CALL_GRAPH:-lbr}"
STEP="${STEP:-1}"
STOP_FRAMES="${STOP_FRAMES:-60}"
STILL_FRAMES="${STILL_FRAMES:-1000}"
PERIOD="${PERIOD:-20}"
BATCH="${BATCH:-10}"
BATCHES="${BATCHES:-100}"
Z="${Z:-6000}"
YAW="${YAW:-0}"
PITCH="${PITCH:-0.3}"
MALLOC="${MALLOC-}"

case "${VARIANT:?}" in
    vd25_e600) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true CACHE_EXPIRY_DELAY=600 ;;
    vd25) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true CACHE_EXPIRY_DELAY=5 ;;
    default_e600) VIEWING_DISTANCE=7168 DISTANT_TERRAIN=false CACHE_EXPIRY_DELAY=600 ;;
    *)
        echo "Unknown variant: ${VARIANT}" >&2
        exit 1
        ;;
esac

test -x "${BUILD:?}/openmw"
test -f "${OPENMW_CFG:?}"

# Measured runs must not overlap builds or another game instance. Only runs labelled smoke* may.
if [[ "${LABEL:?}" != smoke* ]]; then
    BUSY=$(pgrep -a -x 'cc1plus|cc1|mold|ld|cmake|make|openmw|openmw-cs' || true)
    if [[ "${BUSY}" ]]; then
        echo "Refusing a measured run while other heavy processes run (label it smoke* to override):" >&2
        echo "${BUSY}" >&2
        exit 1
    fi
fi

# Package temperature of an Intel (coretemp) or AMD (k10temp) CPU, 0 without lm_sensors.
cpu_temp() {
    sensors -u 2> /dev/null | awk '
        /^(Package id 0|Tctl):/ { p = 1 }
        p && /temp1_input/ { printf "%d\n", $2; found = 1; exit }
        END { if (!found) print 0 }'
}

gpu_temp() {
    nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2> /dev/null || echo 0
}

COOL_CPU="${COOL_CPU:-60}"
COOL_GPU="${COOL_GPU:-55}"
COOL_MAX_S="${COOL_MAX_S:-600}"
COOL_WAITED=0
if [[ "${LABEL:?}" != smoke* ]]; then
    while (($(cpu_temp) >= COOL_CPU || $(gpu_temp) >= COOL_GPU)) && ((COOL_WAITED < COOL_MAX_S)); do
        sleep 5
        COOL_WAITED=$((COOL_WAITED + 5))
    done
fi

rm -rf "${RUN:?}"
mkdir -p "${RUN:?}" "${USER_DATA:?}"

grep -v -E '^(content|groundcover)=' "${OPENMW_CFG:?}" > "${RUN:?}/openmw.cfg"
printf 'content=%s\n' Morrowind.esm Tribunal.esm Bloodmoon.esm >> "${RUN:?}/openmw.cfg"

cat > "${RUN:?}/settings.cfg" << EOF
[Camera]
viewing distance = ${VIEWING_DISTANCE:?}

[Terrain]
distant terrain = ${DISTANT_TERRAIN:?}

[Cells]
cache expiry delay = ${CACHE_EXPIRY_DELAY:?}

# Unrelated to object paging; navmesh generation loads the CPU and its navmesh.db cache in user_data would make the
# first run of each build differ from the later ones.
[Navigator]
enable = false

[Video]
resolution x = 1280
resolution y = 720
window mode = 2
vsync mode = 0
framerate limit = 0

[Post Processing]
enabled = false
EOF

# The scenario reads its parameters from scripts/issue_7610_config.lua in the VFS; the run directory is the data-local
# directory.
mkdir -p "${RUN:?}/scripts"
# Route (cell coordinates) clockwise along the coast of Vvardenfell, around Red Mountain, ending in Balmora:
# Seyda Neen, Hla Oad, Gnaar Mok, Gnisis, Khuul, Dagon Fel, Vos, Sadrith Mora, Molag Mar, Vivec, Pelagiad, Balmora.
cat > "${RUN:?}/scripts/issue_7610_config.lua" << EOF
return {
    route = {
        { -2, -9 }, { -6, -5 }, { -8, 3 }, { -11, 11 }, { -9, 17 }, { 7, 22 },
        { 11, 14 }, { 17, 4 }, { 12, -8 }, { 3, -11 }, { 0, -7 }, { -3, -2 },
    },
    step = ${STEP:?},
    stopFrames = ${STOP_FRAMES:?},
    z = ${Z:?},
    yaw = ${YAW:?},
    pitch = ${PITCH:?},
    period = ${PERIOD:?},
    batch = ${BATCH:?},
    batches = ${BATCHES:?},
    phases = {
        { name = 'travel' },
        { name = 'still', frames = ${STILL_FRAMES:?} },
        { name = 'blacklist', frames = $((PERIOD * (BATCHES + 2))) },
    },
}
EOF

cat > "${RUN:?}/startup.txt" << EOF
DisableVanityMode
player->SetFlying 1
player->SetInvisible 1
set GameHour to 12
EOF

{
    echo "name=${NAME:?}"
    echo "openmw=$("${BUILD:?}/openmw" --version 2> /dev/null | grep -E '^(OpenMW version|Revision)' | tr '\n' ' ')"
    echo "variant=${VARIANT:?} viewing_distance=${VIEWING_DISTANCE:?} distant_terrain=${DISTANT_TERRAIN:?}" \
        "cache_expiry_delay=${CACHE_EXPIRY_DELAY:?}"
    echo "scenario step=${STEP:?} stop_frames=${STOP_FRAMES:?} still_frames=${STILL_FRAMES:?} period=${PERIOD:?}" \
        "batch=${BATCH:?} batches=${BATCHES:?} z=${Z:?} yaw=${YAW:?} pitch=${PITCH:?}"
    echo "stats=${STATS}"
    echo "perf=${PERF:?} perf_freq=${PERF_FREQ:?} perf_call_graph=${PERF_CALL_GRAPH:?}"
    echo "sdl_video_driver=x11"
    echo "malloc=${MALLOC:-glibc}"
    # The CPU frequency policy must be the same for all compared runs.
    echo "cpu_governor=$(sort -u /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor 2> /dev/null | tr '\n' ' ')"
    echo "cpu_max_khz=$(sort -u /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq 2> /dev/null | tr '\n' ' ')"
    echo "cpu_min_khz=$(sort -u /sys/devices/system/cpu/cpu*/cpufreq/scaling_min_freq 2> /dev/null | tr '\n' ' ')"
    echo "gpu_start=$(nvidia-smi --query-gpu=temperature.gpu,clocks.sm,clocks.mem,pstate \
        --format=csv,noheader 2> /dev/null || true)"
    echo "cpu_temp_start=$(cpu_temp)"
    echo "cool_down_waited_s=${COOL_WAITED:?} (targets cpu<${COOL_CPU:?} gpu<${COOL_GPU:?})"
    echo "gpu=$(nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2> /dev/null || true)"
} > "${RUN:?}/run.txt"

if [[ "${STATS}" ]]; then
    export OPENMW_OSG_STATS_FILE="${RUN:?}/stats.log"
    export OPENMW_OSG_STATS_LIST="${STATS}"
fi

# Without it a crash waits for an answer to a debuginfod question instead of writing the backtrace.
export OPENMW_DEBUGINFOD="${OPENMW_DEBUGINFOD:-OFF}"

cd "${BUILD:?}"

# The same video driver for every run and build: under Wayland, SDL may pick either.
export SDL_VIDEODRIVER=x11

# perf cannot attach to a running openmw when kernel.yama.ptrace_scope=1 allows ptrace only of descendants, so with
# PERF=1 openmw runs under perf record. Recording starts disabled (--delay=-1) and is enabled/disabled through a control
# FIFO at the phase markers; SIGUSR2 (--switch-output=signal) closes the travel file. All threads are recorded; the
# analysis filters the main thread (tid = pid of openmw, saved to openmw_pid.txt).
PERF_COMMAND=()
if [[ "${PERF:?}" == 1 ]]; then
    mkfifo "${RUN:?}/perf_ctl.fifo" "${RUN:?}/perf_ack.fifo"
    # shellcheck disable=SC2054 # the commas are part of the perf arguments
    PERF_COMMAND=(
        perf record -e cycles:u --user-callchains --call-graph "${PERF_CALL_GRAPH:?}" -F "${PERF_FREQ:?}" --delay=-1
        --control "fifo:${RUN:?}/perf_ctl.fifo,${RUN:?}/perf_ack.fifo" --switch-output=signal
        -o "${RUN:?}/perf.data" --
    )
fi

/usr/bin/time -v -o "${RUN:?}/time.txt" \
    timeout -k 30s -s SIGTERM 20m \
    "${PERF_COMMAND[@]}" \
    env LD_PRELOAD="${MALLOC}" \
    ./openmw \
    --replace config \
    --config "${RUN:?}" \
    --user-data "${USER_DATA:?}" \
    --data-local "${RUN:?}" \
    --data "${MOD:?}/data" \
    --content issue_7610.omwscripts \
    --no-sound \
    --skip-menu \
    --no-grab \
    --random-seed 2284478882 \
    --start 'Seyda Neen' \
    --script-run "${RUN:?}/startup.txt" \
    > "${RUN:?}/stdout.txt" 2>&1 &

OPENMW_WRAPPER_PID=$!

wait_marker() {
    until grep -q -F "${1:?}" "${RUN:?}/openmw.log" 2> /dev/null; do
        kill -0 "${OPENMW_WRAPPER_PID:?}" 2> /dev/null || return 1
        sleep 0.2
    done
}

(
    wait_marker 'issue_7610 phase=travel' || exit 0
    OPENMW_PID=$(pgrep -n -x openmw)
    echo "${OPENMW_PID:?}" > "${RUN:?}/openmw_pid.txt"
    if [[ "${MALLOC}" ]]; then
        if grep -q -F "$(basename "${MALLOC:?}")" "/proc/${OPENMW_PID:?}/maps" 2> /dev/null; then
            echo "malloc_loaded=1" > "${RUN:?}/malloc_check.txt"
        else
            echo "malloc_loaded=0" > "${RUN:?}/malloc_check.txt"
        fi
    fi
) &
MALLOC_PID=$!

perf_control() {
    echo "${1:?}" > "${RUN:?}/perf_ctl.fifo"
    read -r _ < "${RUN:?}/perf_ack.fifo"
}

# Enable recording from the phase start marker to its phase_end marker.
record_phase() {
    local phase="${1:?}"
    wait_marker "issue_7610 phase=${phase:?} " || return 1
    perf_control enable
    echo "perf enabled for ${phase:?} at $(date +%T.%N)" >> "${RUN:?}/perf_control.txt"
    wait_marker "issue_7610 phase_end phase=${phase:?} " || true
    perf_control disable
    echo "perf disabled for ${phase:?} at $(date +%T.%N)" >> "${RUN:?}/perf_control.txt"
}

if [[ "${PERF:?}" == 1 ]]; then
    (
        record_phase travel || exit 0
        pkill -USR2 -x perf -P "$(pgrep -n -x timeout)" || pkill -USR2 -n -x perf
        record_phase blacklist || exit 0
    ) &
    PERF_PID=$!
fi

STATUS=0
wait "${OPENMW_WRAPPER_PID:?}" || STATUS=$?

wait "${MALLOC_PID:?}" || true

if [[ "${PERF:?}" == 1 ]]; then
    wait "${PERF_PID:?}" || true
    rm -f "${RUN:?}/perf_ctl.fifo" "${RUN:?}/perf_ack.fifo"
    # --switch-output names the files perf.data.<timestamp>: the first is the travel phase, the last the blacklist
    # phase.
    mapfile -t PERF_FILES < <(find "${RUN:?}" -maxdepth 1 -name 'perf.data.*' | sort)
    if ((${#PERF_FILES[@]} >= 2)); then
        mv "${PERF_FILES[0]:?}" "${RUN:?}/perf_travel.data"
        mv "${PERF_FILES[-1]:?}" "${RUN:?}/perf_blacklist.data"
    fi
fi

{
    echo "exit=${STATUS}"
    echo "gpu_end=$(nvidia-smi --query-gpu=temperature.gpu,clocks.sm,clocks.mem,pstate \
        --format=csv,noheader 2> /dev/null || true)"
    echo "cpu_temp_end=$(cpu_temp)"
    cat "${RUN:?}/malloc_check.txt" 2> /dev/null || true
} >> "${RUN:?}/run.txt"

# A run is valid only if the scenario reached its end, every planned batch was scaled, the vanity camera never took
# over and no Lua script failed.
INVALID=()
grep -q -F 'issue_7610 phase=end' "${RUN:?}/openmw.log" || INVALID+=('no phase=end')
BLACKLIST_DONE="issue_7610 blacklist_done batches=${BATCHES:?} scaled=$((BATCH * BATCHES)) "
grep -q -F "${BLACKLIST_DONE:?}" "${RUN:?}/openmw.log" || INVALID+=('blacklist phase incomplete')
grep -q -F 'issue_7610 vanity_detected' "${RUN:?}/openmw.log" && INVALID+=('vanity camera')
grep -q -E '\[E\].*(Lua|\.lua)|Lua error' "${RUN:?}/openmw.log" && INVALID+=('Lua error')
if [[ "${MALLOC}" ]] && ! grep -q -F 'malloc_loaded=1' "${RUN:?}/malloc_check.txt" 2> /dev/null; then
    INVALID+=('allocator not loaded')
fi
if [[ "${LABEL:?}" == smoke* ]]; then
    INVALID+=('smoke run')
fi
if [[ "${#INVALID[@]}" == 0 ]]; then
    echo "valid=1" >> "${RUN:?}/run.txt"
else
    echo "valid=0 (${INVALID[*]})" >> "${RUN:?}/run.txt"
    [[ "${STATUS}" == 0 ]] && STATUS=2
fi

echo "${RUN:?}"
tail -2 "${RUN:?}/run.txt"
exit "${STATUS}"
