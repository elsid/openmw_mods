#!/bin/bash -e
# Wrapper passed as --omw to scripts/integration_tests.py by run_async_save_checks.py: the runner recreates the
# user data of a suite before it starts openmw, so the character "failing" is copied into it here.
# FAILING_CHARACTER: the character directory to copy; FAILING_CHARACTER_USERDATA: the user data directory of the run;
# FAILING_CHARACTER_OPENMW: the real openmw.
saves="${FAILING_CHARACTER_USERDATA:?}/saves"
mkdir -p "${saves}"
rm -rf "${saves}/failing"
cp -r "${FAILING_CHARACTER:?}" "${saves}/failing"
exec "${FAILING_CHARACTER_OPENMW:?}" "$@"
