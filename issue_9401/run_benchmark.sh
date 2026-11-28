#!/bin/bash -e
# Benchmark for https://gitlab.com/OpenMW/openmw/-/work_items/9401 (Tamriel Rebuilt performance drop in 0.50). Runs the
# scenario of this mod (warmup -> still, or warmup -> turn) above Old Ebonheart in a separate configuration, checks
# that the run is valid and records the machine state.
#
# Usage: run_benchmark.sh <name> <openmw dir> <variant> [label]
#   <name>        name of the measured build, a directory level of the output (e.g. 0.49, 0.50)
#   <openmw dir>  directory with the openmw binary and its resources
#   <variant>     settings variant: vd03 | vd25 | vd25_apr | vd25_nodt | vd25_mod | vd25_mod_qhd | reporter
#   [label]       run label, default: timestamp. Labels starting with "smoke" skip the busy and cool-down checks and
#                 are always marked invalid
# Environment:
#   OPENMW_CFG  openmw.cfg with the data directories, fallback-archive and fallback values of a Tamriel Rebuilt setup
#               (default: ${XDG_CONFIG_HOME:-~/.config}/openmw/openmw.cfg)
#   CONTENT     tr: the content list of OPENMW_CFG as it is;
#               reporter: only the reporter's ESMs (Morrowind, Tribunal, Bloodmoon, Tamriel_Data, TR_Mainland).
#               Default: reporter for the reporter variant, tr otherwise
#   OUTPUT      output directory (default: issue_9401_output in the current directory)
#   STATS       OPENMW_OSG_STATS_LIST value (default: frame_rate); empty string disables stats collection
#   PERF        if 1, perf record the "still" phase (PERF_DELAY s after the marker, PERF_SECONDS s long)
#   SCENARIO    measure (default): warmup 1000 + still 3000 frames, fixed view;
#               scan: warmup 600 + one full turn over 3600 frames, to choose the view
#   X Y Z       player position (default: above the Old Ebonheart market street, z 2000 = ~1200 above it, over the
#               lower-city roofs)
#   YAW PITCH   view in radians (yaw 0 = north, +pi/2 = east; positive pitch looks down). Default: west, 0.3 down
#   MALLOC      allocator preloaded into openmw only (path to a shared library such as mimalloc; default: empty =
#               glibc malloc); checked in /proc/<pid>/maps, a run that asked for it but did not get it is invalid
#   SHOT        if 1 (default), screenshots of the game window 5 s after the still phase starts and 5 s before it ends;
#               needs xdotool and ImageMagick's import
#   COOL_CPU COOL_GPU COOL_MAX_S  measured runs wait until the CPU package is below COOL_CPU (default 60) and the GPU
#               below COOL_GPU (default 55) degrees, at most COOL_MAX_S (default 600) seconds; temperatures come from
#               lm_sensors and nvidia-smi when they are installed
#
# The game runs under X11 (SDL_VIDEODRIVER=x11) for every run and build: on native Wayland the window cannot be
# captured.
#
# Writes only under OUTPUT/<name>/<variant>/<label>/ and OUTPUT/<name>/user_data. analyze.py reads the results.

MOD=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
NAME="${1:?name}"
BUILD=$(realpath "${2:?openmw dir}")
VARIANT="${3:?variant}"
LABEL="${4:-$(date +%Y-%m-%dT%H-%M-%S)}"
OPENMW_CFG="${OPENMW_CFG:-${XDG_CONFIG_HOME:-${HOME:?}/.config}/openmw/openmw.cfg}"
OUTPUT=$(realpath "${OUTPUT:-issue_9401_output}")
ROOT="${OUTPUT:?}/${NAME:?}"
RUN="${ROOT:?}/${VARIANT:?}/${LABEL:?}"
USER_DATA="${ROOT:?}/user_data"
STATS="${STATS-frame_rate}"
PERF="${PERF:-0}"
PERF_DELAY="${PERF_DELAY:-5}"
PERF_SECONDS="${PERF_SECONDS:-3}"
SCENARIO="${SCENARIO:-measure}"
X="${X:-58944.8}"
Y="${Y:--151545}"
Z="${Z:-2000}"
YAW="${YAW:--1.5708}"
PITCH="${PITCH:-0.3}"
SHOT="${SHOT:-1}"
MALLOC="${MALLOC-}"

case "${VARIANT:?}" in
    vd03) VIEWING_DISTANCE=2458 DISTANT_TERRAIN=true ACTORS_PROCESSING_RANGE=7168 ;;
    vd25) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true ACTORS_PROCESSING_RANGE=7168 ;;
    vd25_apr) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true ACTORS_PROCESSING_RANGE=3584 ;;
    vd25_nodt) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=false ACTORS_PROCESSING_RANGE=7168 ;;
    # vd25 + rendering settings a typical modded setup enables but the defaults do not: shader water with refraction
    # and reflections up to actors, shadows, auto normal/specular maps, soft particles, more lights.
    vd25_mod) VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true ACTORS_PROCESSING_RANGE=7168 MODDED=1 ;;
    # vd25_mod at 2560x1440, to make the GPU the bottleneck on a machine where 1280x720 is CPU-bound.
    vd25_mod_qhd)
        VIEWING_DISTANCE=20480 DISTANT_TERRAIN=true ACTORS_PROCESSING_RANGE=7168 MODDED=1 RES_X=2560 RES_Y=1440
        ;;
    # The reporter's settings.cfg from the issue (reporter_settings.cfg) at 1920x1080.
    reporter) REPORTER=1 RES_X=1920 RES_Y=1080 ;;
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

# Measured runs start cool so every run has the same thermal headroom.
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

CONTENT="${CONTENT:-$([[ "${REPORTER:-0}" == 1 ]] && echo reporter || echo tr)}"
case "${CONTENT:?}" in
    tr) cp "${OPENMW_CFG:?}" "${RUN:?}/openmw.cfg" ;;
    reporter)
        grep -v -E '^(content|groundcover)=' "${OPENMW_CFG:?}" > "${RUN:?}/openmw.cfg"
        printf 'content=%s\n' Morrowind.esm Tribunal.esm Bloodmoon.esm Tamriel_Data.esm TR_Mainland.esm \
            >> "${RUN:?}/openmw.cfg"
        ;;
    *)
        echo "Unknown content: ${CONTENT}" >&2
        exit 1
        ;;
esac

if [[ "${REPORTER:-0}" == 1 ]]; then
    cp "${MOD:?}/reporter_settings.cfg" "${RUN:?}/settings.cfg"
    cat >> "${RUN:?}/settings.cfg" << EOF

[Video]
resolution x = ${RES_X:?}
resolution y = ${RES_Y:?}
window mode = 2
vsync mode = 0
framerate limit = 0

[Post Processing]
enabled = false
EOF
else
    cat > "${RUN:?}/settings.cfg" << EOF
[Camera]
viewing distance = ${VIEWING_DISTANCE:?}

[Terrain]
distant terrain = ${DISTANT_TERRAIN:?}

[Game]
actors processing range = ${ACTORS_PROCESSING_RANGE:?}

[Video]
resolution x = ${RES_X:-1280}
resolution y = ${RES_Y:-720}
window mode = 2
vsync mode = 0
framerate limit = 0

[Post Processing]
enabled = false
EOF
fi

if [[ "${MODDED:-0}" == 1 ]]; then
    cat >> "${RUN:?}/settings.cfg" << EOF

[Water]
shader = true
refraction = true
reflection detail = 4
rtt size = 1024

[Shadows]
enable shadows = true
actor shadows = true
player shadows = true
terrain shadows = true
object shadows = true

[Shaders]
lighting method = shaders
max lights = 16
auto use object normal maps = true
auto use object specular maps = true
soft particles = true
antialias alpha test = true
EOF
fi

case "${SCENARIO:?}" in
    measure) PHASES="{ name = 'warmup', frames = 1000 }, { name = 'still', frames = 3000 }" ;;
    scan) PHASES="{ name = 'warmup', frames = 600 }, { name = 'turn', frames = 3600 }" ;;
    *)
        echo "Unknown scenario: ${SCENARIO}" >&2
        exit 1
        ;;
esac

# The scenario reads its parameters from scripts/issue_9401_config.lua in the VFS; the run directory is the data-local
# directory.
mkdir -p "${RUN:?}/scripts"
cat > "${RUN:?}/scripts/issue_9401_config.lua" << EOF
return {
    x = ${X:?},
    y = ${Y:?},
    z = ${Z:?},
    yaw = ${YAW:?},
    pitch = ${PITCH:?},
    phases = { ${PHASES:?} },
}
EOF

cat > "${RUN:?}/startup.txt" << EOF
DisableVanityMode
player->SetFlying 1
player->SetInvisible 1
set GameHour to 12
ChangeWeather "Old Ebonheart Region" 0
EOF

{
    echo "name=${NAME:?}"
    echo "openmw=$("${BUILD:?}/openmw" --version 2> /dev/null | grep -E '^(OpenMW version|Revision)' | tr '\n' ' ')"
    echo "variant=${VARIANT:?}"
    echo "content=${CONTENT:?}"
    echo "scenario=${SCENARIO:?} x=${X:?} y=${Y:?} z=${Z:?} yaw=${YAW:?} pitch=${PITCH:?}"
    echo "stats=${STATS}"
    echo "perf=${PERF:?}"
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

export SDL_VIDEODRIVER=x11

/usr/bin/time -v -o "${RUN:?}/time.txt" \
    timeout -k 30s -s SIGTERM 15m \
    env LD_PRELOAD="${MALLOC}" \
    ./openmw \
    --replace config \
    --config "${RUN:?}" \
    --user-data "${USER_DATA:?}" \
    --data-local "${RUN:?}" \
    --data "${MOD:?}/data" \
    --content issue_9401.omwscripts \
    --no-sound \
    --skip-menu \
    --no-grab \
    --random-seed 2284478882 \
    --start 'Old Ebonheart' \
    --script-run "${RUN:?}/startup.txt" \
    > "${RUN:?}/stdout.txt" 2>&1 &

OPENMW_WRAPPER_PID=$!

wait_marker() {
    until grep -q -E "${1:?}" "${RUN:?}/openmw.log" 2> /dev/null; do
        kill -0 "${OPENMW_WRAPPER_PID:?}" 2> /dev/null || return 1
        sleep 0.5
    done
}

if [[ "${MALLOC}" ]]; then
    (
        wait_marker 'issue_9401 phase=warmup' || exit 0
        OPENMW_PID=$(pgrep -n -x openmw)
        if grep -q -F "$(basename "${MALLOC:?}")" "/proc/${OPENMW_PID:?}/maps" 2> /dev/null; then
            echo "malloc_loaded=1" > "${RUN:?}/malloc_check.txt"
        else
            echo "malloc_loaded=0" > "${RUN:?}/malloc_check.txt"
        fi
    ) &
    MALLOC_PID=$!
fi

if [[ "${PERF:?}" == 1 ]]; then
    (
        wait_marker 'issue_9401 phase=still' || exit 0
        sleep "${PERF_DELAY:?}"
        OPENMW_PID=$(pgrep -n -x openmw)
        perf record --call-graph dwarf,32768 -F 499 -p "${OPENMW_PID:?}" -o "${RUN:?}/perf.data" \
            -- sleep "${PERF_SECONDS:?}" > "${RUN:?}/perf_record.txt" 2>&1
    ) &
    PERF_PID=$!
fi

if [[ "${SHOT:?}" == 1 ]] && command -v xdotool > /dev/null && command -v import > /dev/null; then
    (
        wait_marker 'issue_9401 phase=still' || exit 0
        OPENMW_PID=$(pgrep -n -x openmw)
        WINDOW=$(xdotool search --pid "${OPENMW_PID:?}" 2> /dev/null | tail -1)
        [[ "${WINDOW}" ]] || exit 0
        sleep 5
        import -window "${WINDOW:?}" "${RUN:?}/still_start.png" 2> /dev/null || true
        # GPU state under load (the end-of-run values are taken after the game quit and show idle clocks).
        nvidia-smi \
            --query-gpu=temperature.gpu,clocks.sm,clocks.mem,pstate,utilization.gpu,clocks_throttle_reasons.active \
            --format=csv,noheader > "${RUN:?}/gpu_still.txt" 2> /dev/null || true
        until grep -q -E 'issue_9401 phase=(end|turn)' "${RUN:?}/openmw.log" 2> /dev/null; do
            kill -0 "${OPENMW_WRAPPER_PID:?}" 2> /dev/null || exit 0
            # The still phase is 3000 frames; take the second shot when ~5 s are left based on the frame markers.
            if grep -q -E 'issue_9401 track frame=3[89]00 ' "${RUN:?}/openmw.log" 2> /dev/null; then
                import -window "${WINDOW:?}" "${RUN:?}/still_end.png" 2> /dev/null || true
                exit 0
            fi
            sleep 0.5
        done
    ) &
    SHOT_PID=$!
fi

STATUS=0
wait "${OPENMW_WRAPPER_PID:?}" || STATUS=$?

if [[ "${SHOT_PID:-}" ]]; then
    wait "${SHOT_PID:?}" || true
fi

if [[ "${MALLOC}" ]]; then
    wait "${MALLOC_PID:?}" || true
fi

if [[ "${PERF:?}" == 1 ]]; then
    wait "${PERF_PID:?}" || true
fi

{
    echo "exit=${STATUS}"
    echo "gpu_end=$(nvidia-smi --query-gpu=temperature.gpu,clocks.sm,clocks.mem,pstate \
        --format=csv,noheader 2> /dev/null || true)"
    echo "cpu_temp_end=$(cpu_temp)"
    cat "${RUN:?}/malloc_check.txt" 2> /dev/null || true
    echo "gpu_still=$(cat "${RUN:?}/gpu_still.txt" 2> /dev/null || true)"
} >> "${RUN:?}/run.txt"

# A run is valid only if the scenario reached its end, the vanity camera never took over (it orbits the player and
# changes what is rendered) and no Lua script failed.
INVALID=()
grep -q -F 'issue_9401 phase=end' "${RUN:?}/openmw.log" || INVALID+=('no phase=end')
grep -q -F 'issue_9401 vanity_detected' "${RUN:?}/openmw.log" && INVALID+=('vanity camera')
grep -q -F 'issue_9401 view_changed' "${RUN:?}/openmw.log" && INVALID+=('view changed')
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
