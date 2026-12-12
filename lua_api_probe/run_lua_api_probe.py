#!/usr/bin/env python3

import collections
import csv
import dataclasses
import os
import pathlib
import queue
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

import click

HERE = pathlib.Path(__file__).resolve().parent
MOD_DATA = HERE / 'data'
ERROR_LINE = re.compile(r'^\[\d\d:\d\d:\d\d\.\d{3} E\] ')
STATES = (
    'noGame',
    'failedLoad',
    'running',
    'deadPlayer',
    'mainMenuOverGame',
    'newGameRequested',
    'loadRequested',
    'chargen',
)
STATES_WITHOUT_GAME = ('noGame', 'failedLoad')
# The state at startup: a process can be in it only once, for its first cell.
FIRST_ONLY_STATES = ('noGame',)
CONTEXTS = ('menu', 'global', 'player', 'load')
ASAN_ERROR = re.compile(r'ERROR: AddressSanitizer: (\S+)')
ASAN_FRAME = re.compile(r'^\s*#\d+ 0x[0-9a-f]+ in (\S+)')
GDB_FRAME = re.compile(r'^#\d+\s+(?:0x[0-9a-f]+ in )?(\S+)')
SKIPPED_FRAMES = re.compile(r'^(__asan|__interceptor|__sanitizer|__ubsan|__GI_|__pthread_kill|raise$|abort$)')


@dataclasses.dataclass
class Cell:
    id: str
    context: str
    state: str
    code: str


@dataclasses.dataclass
class CellResult:
    result: str = 'lost'
    detail: str = ''
    after: str = ''
    logged_errors: list = dataclasses.field(default_factory=list)
    notes: list = dataclasses.field(default_factory=list)
    run: str = ''


def lua_string(value):
    return '"' + value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'


def read_cells(path, states, contexts, id_filter):
    cells = list()
    with open(path, newline='') as stream:
        rows = csv.DictReader((line for line in stream if not line.startswith('#')), delimiter='\t')
        for row in rows:
            context = row['context']
            if context not in CONTEXTS:
                sys.exit(f'{path}: unknown context {context!r} of {row["id"]!r}')
            if context == 'load' and row['state'] != 'noGame':
                sys.exit(f'{path}: load cells run at startup, their state must be noGame: {row["id"]!r}')
            if row['state'] == '*':
                row_states = [v for v in STATES if context == 'menu' or v not in STATES_WITHOUT_GAME]
            else:
                row_states = row['state'].split(',')
            for state in row_states:
                if state not in STATES:
                    sys.exit(f'{path}: unknown state {state!r} of {row["id"]!r}')
                cell = Cell(id=f'{row["id"]}@{state}', context=context, state=state, code=row['code'] or '')
                if (not states or state in states) and (not contexts or context in contexts):
                    if id_filter is None or re.search(id_filter, cell.id):
                        cells.append(cell)
    return cells


def add_baselines(cells):
    result = list()
    seen = set()
    for cell in cells:
        key = (cell.context, cell.state)
        if key not in seen:
            seen.add(key)
            result.append(
                Cell(id=f'baseline:{cell.context}@{cell.state}', context=cell.context, state=cell.state, code='')
            )
        result.append(cell)
    return result


def make_batches(cells, batch):
    by_state = collections.defaultdict(list)
    for cell in cells:
        by_state[cell.state].append(cell)
    batches = list()
    for state in STATES:
        state_cells = by_state.get(state, [])
        size = 1 if state in FIRST_ONLY_STATES else batch
        for i in range(0, len(state_cells), size):
            batches.append(state_cells[i : i + size])
    return batches


def write_probe_config(path, mode, cells, frames):
    path.mkdir(parents=True, exist_ok=True)
    lines = ['return {', f'    mode = {lua_string(mode)},', f'    frames = {frames},', '    cells = {']
    for cell in cells:
        lines.append(
            f'        {{ id = {lua_string(cell.id)}, context = {lua_string(cell.context)}, '
            f'state = {lua_string(cell.state)},'
        )
        lines.append(f'            run = function(probe) {cell.code}\nend }},')
    lines += ['    },', '}', '']
    module = path / 'probe_config.lua'
    module.write_text('\n'.join(lines))
    for checker in (['luajit', '-b', module, '/dev/null'], ['luac', '-p', module]):
        if shutil.which(checker[0]):
            result = subprocess.run(checker, capture_output=True, text=True, check=False)
            if result.returncode != 0:
                sys.exit(f'Lua syntax error in the cells: {result.stderr.strip()}')
            break


@dataclasses.dataclass
class Setup:
    openmw: pathlib.Path
    data: tuple
    configs: tuple
    content: tuple
    resolution: str
    timeout: float
    frames: int
    output: pathlib.Path
    batch: int = 1
    user_files: tuple = ()


def write_run_config(run_dir, setup, mode, cells):
    shutil.rmtree(run_dir, ignore_errors=True)
    run_dir.mkdir(parents=True)
    write_probe_config(run_dir / 'probe_config', mode, cells, setup.frames)
    lines = [f'user-data="{run_dir / "userdata"}"', f'data-local="{run_dir / "data-local"}"']
    lines += [f'data="{pathlib.Path(v).resolve()}"' for v in setup.data]
    lines += [f'data="{MOD_DATA}"', f'data="{run_dir / "probe_config"}"']
    lines += [f'content={v}' for v in setup.content]
    lines.append('content=lua_api_probe.omwscripts')
    (run_dir / 'openmw.cfg').write_text('\n'.join(lines) + '\n')
    width, _, height = setup.resolution.partition('x')
    (run_dir / 'settings.cfg').write_text(
        f'[Video]\nresolution x = {width}\nresolution y = {height}\nfullscreen = false\nframerate limit = 60\n'
        '[Lua]\nlua profiler = true\nmemory limit = 268435456\n'
    )
    for name, source in setup.user_files:
        target = run_dir / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)


def make_command(run_dir, setup):
    command = [str(setup.openmw), '--replace=config']
    for config in setup.configs:
        command += ['--config', str(pathlib.Path(config).resolve())]
    command += ['--config', str(run_dir), '--no-grab']
    return command


def read_lines(stream, lines):
    for line in stream:
        lines.put(line)
    lines.put(None)


def kill_group(process):
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def describe_exit(returncode):
    if returncode is None:
        return 'still running'
    if returncode < 0:
        try:
            return signal.Signals(-returncode).name
        except ValueError:
            return f'signal {-returncode}'
    return f'exit code {returncode}'


def top_frames(names, count=3):
    return [v for v in names if not SKIPPED_FRAMES.match(v)][:count]


def parse_asan(lines):
    kind = None
    frames = list()
    for line in lines:
        if kind is None:
            match = ASAN_ERROR.search(line)
            if match:
                kind = match.group(1)
            continue
        match = ASAN_FRAME.match(line)
        if match:
            frames.append(match.group(1))
        elif frames:
            break
    if kind is None:
        return None
    return f'AddressSanitizer {kind} in {" < ".join(top_frames(frames))}'


def parse_crash_log(path):
    if not path.is_file():
        return None
    frames = list()
    after_handler = False
    for line in path.read_text(errors='replace').splitlines():
        if '<signal handler called>' in line:
            after_handler = True
            frames = list()
            continue
        if after_handler:
            match = GDB_FRAME.match(line)
            if match:
                frames.append(match.group(1))
            elif frames:
                break
    return ' < '.join(top_frames(frames)) if frames else None


def run_process(run_dir, setup, crash_catcher):
    env = dict(os.environ, TMPDIR=str(run_dir), TEMP=str(run_dir))
    if crash_catcher:
        env.pop('OPENMW_DISABLE_CRASH_CATCHER', None)
        env['OPENMW_DEBUGINFOD'] = 'OFF'
    else:
        env['OPENMW_DISABLE_CRASH_CATCHER'] = '1'
    lines = queue.Queue()
    output = list()
    hung = False
    with (
        open(run_dir / 'stdout.log', 'w') as log,
        subprocess.Popen(
            make_command(run_dir, setup),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            encoding='utf-8',
            errors='replace',
            env=env,
            start_new_session=True,
        ) as process,
    ):
        threading.Thread(target=read_lines, args=(process.stdout, lines), daemon=True).start()
        while True:
            try:
                line = lines.get(timeout=setup.timeout)
            except queue.Empty:
                hung = True
                break
            if line is None:
                break
            log.write(line)
            output.append(line)
            if crash_catcher and (run_dir / 'openmw-crash.log').is_file():
                break
        if crash_catcher:
            wait_for_crash_log(run_dir / 'openmw-crash.log', process, setup.timeout)
        kill_group(process)
        process.wait()
    return output, hung, process.returncode


def wait_for_crash_log(path, process, timeout):
    deadline = time.monotonic() + timeout
    size = -1
    while time.monotonic() < deadline and process.poll() is None:
        current = path.stat().st_size if path.is_file() else -1
        if current >= 0 and current == size:
            return
        size = current
        time.sleep(5)


def field(line, marker):
    return line.split(marker, 1)[1].strip('\n').lstrip('\t').split('\t')


def parse_output(output, results):
    started = None
    for line in output:
        if 'PROBE_START' in line:
            started = field(line, 'PROBE_START')[0]
            results.setdefault(started, CellResult())
        elif 'PROBE_RESULT' in line:
            parts = field(line, 'PROBE_RESULT')
            cell_result = results.setdefault(parts[0], CellResult())
            cell_result.result = parts[1]
            cell_result.detail = parts[2] if len(parts) > 2 else ''
        elif 'PROBE_NOTE' in line:
            parts = field(line, 'PROBE_NOTE')
            results.setdefault(parts[0], CellResult()).notes.append('\t'.join(parts[1:]))
        elif 'PROBE_AFTER' in line:
            parts = field(line, 'PROBE_AFTER')
            results.setdefault(parts[0], CellResult()).after = ' '.join(parts[1:])
        elif 'PROBE_DONE' in line:
            started = None
        elif started is not None and ('Lua error' in line or ERROR_LINE.match(line)):
            results[started].logged_errors.append(line.split('] ', 1)[-1].strip())
    return started


def run_cells(cells, setup, crash_frames):
    results = dict()
    batches = make_batches(cells, setup.batch)
    run_number = 0
    while batches:
        batch = batches.pop(0)
        run_dir = setup.output / 'runs' / f'{run_number:04}'
        run_number += 1
        write_run_config(run_dir, setup, 'cells', batch)
        started_at = time.monotonic()
        output, hung, returncode = run_process(run_dir, setup, crash_catcher=False)
        for cell in batch:
            results.setdefault(cell.id, CellResult()).run = run_dir.name
        unfinished = parse_output(output, results)
        finished = any('PROBE_FINISHED' in v for v in output)
        print(
            f'run {run_dir.name}: {len(batch)} cells of {batch[0].state}, {time.monotonic() - started_at:.1f} s, '
            f'{"hang" if hung else describe_exit(returncode)}',
            flush=True,
        )
        if finished and not hung:
            continue
        if unfinished is None:
            for cell in batch:
                if results[cell.id].result == 'lost':
                    results[
                        cell.id
                    ].detail = f'openmw {"hung" if hung else describe_exit(returncode)} outside of a cell'
            continue
        cell_result = results[unfinished]
        if hung:
            cell_result.result = 'hang'
            cell_result.detail = f'no output for {setup.timeout:g} s'
        else:
            cell_result.result = 'crash'
            cell_result.detail = parse_asan(output) or describe_exit(returncode)
            if crash_frames and 'AddressSanitizer' not in cell_result.detail:
                cell = next(v for v in batch if v.id == unfinished)
                frames = rerun_for_crash_frames(cell, setup, run_dir)
                cell_result.detail += f' in {frames}' if frames else ' (no crash log)'
        print(f'    {cell_result.result} in {unfinished}: {cell_result.detail}', flush=True)
        remaining = batch[[v.id for v in batch].index(unfinished) + 1 :]
        if remaining:
            batches.insert(0, remaining)
    return results


def rerun_for_crash_frames(cell, setup, run_dir):
    crash_dir = run_dir.with_name(run_dir.name + '.crash')
    write_run_config(crash_dir, setup, 'cells', [cell])
    run_process(crash_dir, setup, crash_catcher=True)
    return parse_crash_log(crash_dir / 'openmw-crash.log')


def write_results(cells, results, path):
    baselines = {k: v.after for k, v in results.items() if k.startswith('baseline:')}
    baseline_logged = {k: set(v.logged_errors) for k, v in results.items() if k.startswith('baseline:')}

    def new_logged(cell, result):
        known = baseline_logged.get(f'baseline:{cell.context}@{cell.state}', set())
        return [v for v in result.logged_errors if v not in known]

    with open(path, 'w', newline='') as stream:
        writer = csv.writer(
            stream, delimiter='\t', lineterminator='\n', quoting=csv.QUOTE_NONE, quotechar=None, escapechar='\\'
        )
        writer.writerow(
            ['id', 'context', 'state', 'result', 'detail', 'after', 'baseline_after', 'logged_errors', 'run']
        )
        for cell in cells:
            result = results.get(cell.id, CellResult())
            baseline = baselines.get(f'baseline:{cell.context}@{cell.state}', '')
            logged = ''
            if result.logged_errors:
                new = new_logged(cell, result)
                logged = f'{len(result.logged_errors)}, {len(new)} new' + (f': {new[0]}' if new else '')
            writer.writerow(
                [
                    cell.id,
                    cell.context,
                    cell.state,
                    result.result,
                    result.detail,
                    result.after,
                    baseline,
                    logged,
                    result.run,
                ]
            )
    with open(path.with_name('notes.tsv'), 'w') as stream:
        stream.write('id\tnote\n')
        for cell in cells:
            for note in results.get(cell.id, CellResult()).notes:
                stream.write(f'{cell.id}\t{note}\n')
    counts = collections.Counter(results.get(v.id, CellResult()).result for v in cells)
    print('results: ' + ', '.join(f'{v} {k}' for k, v in sorted(counts.items())))
    for cell in cells:
        result = results.get(cell.id, CellResult())
        baseline = baselines.get(f'baseline:{cell.context}@{cell.state}', '')
        if result.result in ('crash', 'hang', 'lost'):
            print(f'{result.result.upper()}\t{cell.id}\t{result.detail}')
        elif not cell.id.startswith('baseline:') and baseline and result.after and result.after != baseline:
            print(f'AFTER\t{cell.id}\t{result.after} (baseline: {baseline})')
        new = new_logged(cell, result)
        if new and not cell.id.startswith('baseline:'):
            print(f'LOGGED\t{cell.id}\t{len(new)} lines not in the baseline, first: {new[0]}')
    print(f'Results: {path}')


common_options = [
    click.option(
        '--openmw',
        'openmw_binary',
        required=True,
        type=click.Path(exists=True, dir_okay=False, path_type=pathlib.Path),
        help='The openmw binary.',
    ),
    click.option('--data', multiple=True, help='Data directory of the content. Repeatable.'),
    click.option('--content', multiple=True, help='Content file, in load order. Repeatable.'),
    click.option(
        '--config',
        'configs',
        multiple=True,
        help='Config directory layered below the generated one, e.g. for its settings.cfg. Repeatable.',
    ),
    click.option('--resolution', default='640x480', show_default=True, help='Window size.'),
    click.option(
        '--timeout', default=60.0, show_default=True, help='Seconds without openmw output that count as a hang.'
    ),
    click.option(
        '--output', required=True, type=click.Path(file_okay=False, path_type=pathlib.Path), help='Result directory.'
    ),
]


def with_common_options(function):
    for option in reversed(common_options):
        function = option(function)
    return function


def make_setup(openmw_binary, data, content, configs, resolution, timeout, frames, output):
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    return Setup(
        openmw=openmw_binary.resolve(),
        data=data,
        configs=configs,
        content=content,
        resolution=resolution,
        timeout=timeout,
        frames=frames,
        output=output,
    )


@click.group(
    help='Calls Lua API entries of OpenMW in chosen states of the game and records what each call did. Run it inside '
    'a virtual X server, e.g. xvfb-run.'
)
def main():
    pass


@main.command(
    help='Runs the cells of a table, a TSV file with the columns id, context (menu, global or player), state and '
    'code, and writes results.tsv to the output directory. code is the body of a Lua function(probe) that runs in '
    'the context after the menu script brought the game into the state; what it returns or raises is recorded. state '
    f'is one of {", ".join(STATES)}, a comma separated list of them, or * for all (for global and player cells all '
    'with a game). Each cell gets an id of the form ID@STATE, and each context and state a baseline cell with no code. '
    'A batch of cells of one state runs in one openmw, the state is set up again before each cell; a crash or hang '
    'ends the batch and its remaining cells run in a new openmw. For a crash without an AddressSanitizer report the '
    'cell runs once more with the crash catcher on, and the frames below the signal handler in openmw-crash.log are '
    'recorded. After each cell the menu script waits for some frames and records the menu state and whether the '
    'simulation time advanced; a cell where that differs from its baseline is listed.'
)
@with_common_options
@click.option(
    '--cells',
    'cells_path',
    required=True,
    type=click.Path(exists=True, dir_okay=False, path_type=pathlib.Path),
    help='Table of cells.',
)
@click.option('--state', 'states', multiple=True, type=click.Choice(STATES), help='Only these states. Repeatable.')
@click.option(
    '--context', 'contexts', multiple=True, type=click.Choice(CONTEXTS), help='Only these contexts. Repeatable.'
)
@click.option('--id_filter', default=None, help='Only cells whose ID@STATE matches this regular expression.')
@click.option('--batch', default=1, show_default=True, help='Cells per openmw process.')
@click.option(
    '--frames',
    default=30,
    show_default=True,
    help='Frames to wait after each cell before the simulation time is watched for one second.',
)
@click.option(
    '--user_file',
    'user_files',
    multiple=True,
    help='NAME=PATH: copy PATH to NAME in the directory of each run (its user config and user data) before openmw '
    'starts, e.g. a damaged player_storage.bin. Repeatable.',
)
@click.option(
    '--crash_frames/--no_crash_frames',
    default=True,
    show_default=True,
    help='Run a crashed cell again with the crash catcher on for its frames.',
)
def cells(
    openmw_binary,
    data,
    content,
    configs,
    resolution,
    timeout,
    output,
    cells_path,
    states,
    contexts,
    id_filter,
    batch,
    frames,
    user_files,
    crash_frames,
):
    setup = make_setup(openmw_binary, data, content, configs, resolution, timeout, frames, output)
    pairs = tuple(v.split('=', 1) for v in user_files)
    if any(len(v) != 2 for v in pairs):
        sys.exit('--user_file needs NAME=PATH')
    setup = dataclasses.replace(setup, batch=batch, user_files=tuple((n, pathlib.Path(p).resolve()) for n, p in pairs))
    table = add_baselines(read_cells(cells_path, states, contexts, id_filter))
    if not table:
        sys.exit('no cells')
    print(f'{len(table)} cells', flush=True)
    results = run_cells(table, setup, crash_frames)
    write_results(table, results, setup.output / 'results.tsv')


@main.command(
    help='Writes surface.tsv to the output directory: every name reachable from the packages each script context '
    '(load, menu, global, player) can require, with its type. Methods of userdata types are not listed.'
)
@with_common_options
def surface(openmw_binary, data, content, configs, resolution, timeout, output):
    setup = make_setup(openmw_binary, data, content, configs, resolution, timeout, 0, output)
    run_dir = setup.output / 'runs' / 'surface'
    write_run_config(run_dir, setup, 'surface', [])
    lines, hung, returncode = run_process(run_dir, setup, crash_catcher=False)
    rows = sorted({tuple(field(v, 'SURFACE')[:3]) for v in lines if 'SURFACE\t' in v})
    done = sorted(field(v, 'SURFACE_DONE')[0] for v in lines if 'SURFACE_DONE' in v)
    with open(setup.output / 'surface.tsv', 'w') as stream:
        for row in rows:
            stream.write('\t'.join(row) + '\n')
    print(
        f'{len(rows)} names from the contexts {", ".join(done)}; openmw {"hung" if hung else describe_exit(returncode)}'
    )
    print(f'Surface: {setup.output / "surface.tsv"}')
    if len(done) != 4:
        sys.exit('not every context listed its surface')


if __name__ == '__main__':
    main()
