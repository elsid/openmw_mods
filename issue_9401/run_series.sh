#!/bin/bash -e
# Measured run series for https://gitlab.com/OpenMW/openmw/-/work_items/9401: runs run_benchmark.sh for each build in
# turn (interleaved: A B A B ...) so slow drift (temperature, background load) affects all builds equally. A run
# refused by the busy-machine check (exit 1 before the game starts) is retried after RETRY_S seconds, RETRIES times.
#
# Usage: run_series.sh <variant> <repetitions> <label prefix> <name>=<openmw dir>...
# The environment is passed through to run_benchmark.sh (OPENMW_CFG, CONTENT, OUTPUT, STATS, PERF,
# SCENARIO, X, Y, Z, YAW, PITCH, MALLOC, SHOT, COOL_*).

MOD=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
VARIANT="${1:?variant}"
REPETITIONS="${2:?repetitions}"
PREFIX="${3:?label prefix}"
shift 3
BUILDS=("${@}")
((${#BUILDS[@]} > 0))

RETRY_S="${RETRY_S:-30}"
RETRIES="${RETRIES:-40}"
OUTPUT=$(realpath "${OUTPUT:-issue_9401_output}")
export OUTPUT
LAST="${OUTPUT:?}/series_last.txt"
mkdir -p "${OUTPUT:?}"

for ((i = 1; i <= REPETITIONS; i++)); do
    for BUILD in "${BUILDS[@]}"; do
        NAME="${BUILD%%=*}"
        DIR="${BUILD#*=}"
        if [[ -z "${NAME}" || -z "${DIR}" || "${NAME}" == "${BUILD}" ]]; then
            echo "Expected <name>=<openmw dir>: ${BUILD}" >&2
            exit 1
        fi
        LABEL="${PREFIX:?}${i}"
        for ((attempt = 1; attempt <= RETRIES; attempt++)); do
            STATUS=0
            "${MOD:?}/run_benchmark.sh" "${NAME:?}" "${DIR:?}" "${VARIANT:?}" "${LABEL:?}" > "${LAST:?}" 2>&1 \
                || STATUS=$?
            if [[ "${STATUS}" == 1 ]] && grep -q -F 'Refusing a measured run' "${LAST:?}"; then
                echo "$(date +%T) busy, retry ${attempt}/${RETRIES} for ${NAME} ${LABEL}"
                sleep "${RETRY_S:?}"
                continue
            fi
            break
        done
        echo "$(date +%T) ${NAME} ${VARIANT} ${LABEL} exit=${STATUS} $(grep -h '^valid=' \
            "${OUTPUT:?}/${NAME}/${VARIANT}/${LABEL}/run.txt" 2> /dev/null || echo 'valid=?')"
    done
done
