#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["click", "termtables"]
# ///

import collections
import gzip
import json
import pathlib
import platform
import re
import statistics
import struct
import subprocess

import click
import termtables

GENERATE = re.compile(
    r'SAVE_BENCHMARK generate size=(.+?) k=([\d.]+) objects=(\d+) cells=(\d+) journal=(\d+) ms=([\d.]+)'
)
PHASE = re.compile(r'SAVE_BENCHMARK phase=(global|player) t=([\d.]+)')
SAVE = re.compile(r'SAVE_BENCHMARK save size=(.+?) index=(\d+) start=([\d.]+) end=([\d.]+)')
WRITTEN = re.compile(r"'save benchmark (.+?)' is written to the file in ([\d.]+) ?ms")
# The engine's summary line of a save; binaries that do not log it leave the outcomes table empty.
SAVED = re.compile(
    r"'save benchmark (.+?)' is saved in [\d.]+ms: (?:Lua onSave ([\d.]+)ms, )?waiting for the previous save ([\d.]+)ms"
    r'(?:, waiting for the writer ([\d.]+)ms)?(?:, main thread CPU user ([\d.]+)ms, system ([\d.]+)ms, '
    r'RSS at the request ([\d.]+)MiB)?'
)
COMPLETE = re.compile(r'complete ([\d.]+)ms after the request(?:, peak RSS since the request ([\d.]+)MiB)?')
FRAMES = re.compile(
    r'SAVE_BENCHMARK frames size=(.+?) index=(\d+) before_ms=([\d.]+) saving_ms=([\d.]+) after_ms=([\d.]+)'
)
FAILED = re.compile(r'Failed to save game')
# Near the start of every save; the screenshot line moved to its end once the screenshot came from the next frame.
STARTED = re.compile(r"Writing saved game 'save benchmark ")
LOG_VALUES = {
    'version': re.compile(r'OpenMW version (.+)'),
    'revision': re.compile(r'Revision: (.+)'),
    'gl_renderer': re.compile(r'OpenGL Renderer: (.+)'),
}
METRICS = (
    'blocked_ms',
    'until_global_on_save_ms',
    'cells_ms',
    'after_player_on_save_ms',
    'writer_ms',
    'loading_frames',
    'loading_render_ms',
)
# What a save costs as the player sees it: the added frame time, the waits and the time until the file is written,
# with the memory growth and CPU time of the main thread.
OUTCOMES = (
    'frame_added_ms',
    'engine_added_ms',
    'lua_on_save_ms',
    'next_frame_added_ms',
    'previous_save_wait_ms',
    'writer_wait_ms',
    'complete_ms',
    'peak_rss_growth_mib',
    'cpu_user_ms',
    'cpu_system_ms',
)
# Shown as the maximum: once the allocator keeps the freed memory of the previous save, most saves do not grow at all.
SHOWN_AS_MAX = ('peak_rss_growth_mib',)
SHOWN = ('blocked_ms', 'until_global_on_save_ms', 'cells_ms', 'after_player_on_save_ms', 'writer_ms', 'loading_frames')
PER_RUN = ('blocked_ms', 'until_global_on_save_ms', 'cells_ms', 'after_player_on_save_ms', 'writer_ms')


PROFILE_SUFFIX = '.profile.json'


def read_chunks(data, header_size):
    position = 0
    while position + 8 <= len(data):
        name = data[position : position + 4].decode('latin-1')
        (size,) = struct.unpack_from('<I', data, position + 4)
        yield name, data[position + header_size : position + header_size + size], header_size + size
        position += header_size + size


# A save, or the profile of one that run_save_benchmark.py wrote and deleted the save.
def load_save_profile(path):
    if path.name.endswith(PROFILE_SUFFIX):
        return json.loads(path.read_text())
    return read_save_profile(path)


def read_save_profile(path):
    data = path.read_bytes()
    record_bytes = collections.Counter()
    object_bytes = collections.Counter()
    object_count = collections.Counter()
    for name, body, size in read_chunks(data, 16):
        record_bytes[name] += size
        if name != 'CSTA':
            continue
        current = None
        for sub_name, value, sub_size in read_chunks(body, 8):
            if sub_name == 'OBJE':
                current = value[:4].decode('latin-1')
                object_count[current] += 1
            if current is not None and sub_name != 'MVRF':
                object_bytes[current] += sub_size
    cells = record_bytes['CSTA'] or 1
    return {
        'file_bytes': len(data),
        'cell_bytes': record_bytes['CSTA'],
        'record_types': len(record_bytes),
        'record_share': {name: size / len(data) for name, size in record_bytes.most_common(6)},
        'object_share': {name: size / cells for name, size in object_bytes.most_common(6)},
        'objects': sum(object_count.values()),
    }


def describe(values):
    if not values:
        return None
    ordered = sorted(values)
    return {
        'median': statistics.median(ordered),
        'p90': ordered[int(0.9 * (len(ordered) - 1))],
        'max': ordered[-1],
        'n': len(ordered),
    }


def read_log(path, skip):
    sizes = collections.defaultdict(lambda: {'saves': [], 'generate': None})
    meta = {}
    phases = {}
    last_save = None
    saved = {}
    failures = 0
    # Writes are numbered in the order they start, and the work queue finishes them in that order. A synchronous save
    # logs its own write before its result, an asynchronous one after.
    writes_started = 0
    writes_done = 0
    finished_writes = {}
    save_by_write = {}

    def apply_write(save, written, complete):
        save['writer_ms'] = written
        if complete is not None:
            save['complete_ms'] = float(complete.group(1))
            if complete.group(2) is not None and 'request_rss_mib' in save:
                save['peak_rss_growth_mib'] = float(complete.group(2)) - save['request_rss_mib']

    for line in path.read_text(errors='replace').splitlines():
        for key, pattern in LOG_VALUES.items():
            if key not in meta and (match := pattern.search(line)) is not None:
                meta[key] = match.group(1).strip()
        if FAILED.search(line):
            failures += 1
        if (match := GENERATE.search(line)) is not None:
            sizes[match.group(1)]['generate'] = {
                'k': float(match.group(2)),
                'objects': int(match.group(3)),
                'cells': int(match.group(4)),
                'journal': int(match.group(5)),
                'ms': float(match.group(6)),
            }
        elif (match := PHASE.search(line)) is not None:
            phases[match.group(1)] = float(match.group(2))
        elif (match := SAVE.search(line)) is not None:
            start, end = float(match.group(3)), float(match.group(4))
            save = {
                'index': int(match.group(2)),
                'start': start,
                'end': end,
                'blocked_ms': (end - start) * 1000,
                'overlapped': phases.get('overlapped', False),
            }
            if 'global' in phases and 'player' in phases:
                save['until_global_on_save_ms'] = (phases['global'] - start) * 1000
                save['cells_ms'] = (phases['player'] - phases['global']) * 1000
                save['after_player_on_save_ms'] = (end - phases['player']) * 1000
            write = phases.get('write')
            phases = {}
            save.update(saved)
            saved = {}
            sizes[match.group(1)]['saves'].append(save)
            last_save = save
            if write is not None:
                if write in finished_writes:
                    apply_write(save, *finished_writes.pop(write))
                else:
                    save_by_write[write] = save
        elif (match := SAVED.search(line)) is not None:
            saved = {'previous_save_wait_ms': float(match.group(3))}
            if match.group(2) is not None:
                saved['lua_on_save_ms'] = float(match.group(2))
            if match.group(4) is not None:
                saved['writer_wait_ms'] = float(match.group(4))
            if match.group(5) is not None:
                saved['cpu_user_ms'] = float(match.group(5))
                saved['cpu_system_ms'] = float(match.group(6))
                saved['request_rss_mib'] = float(match.group(7))
        elif (match := FRAMES.search(line)) is not None:
            if last_save is not None and last_save['index'] == int(match.group(2)):
                before, saving, after = (float(match.group(i)) for i in (3, 4, 5))
                last_save['frame_added_ms'] = saving - before
                last_save['next_frame_added_ms'] = after - before
                if 'lua_on_save_ms' in last_save:
                    last_save['engine_added_ms'] = saving - before - last_save['lua_on_save_ms']
        elif STARTED.search(line):
            writes_started += 1
            phases['started'] = True
            phases['write'] = writes_started
        elif (match := WRITTEN.search(line)) is not None:
            writes_done += 1
            # An earlier save's write ended while this save ran: they competed, or this one waited for it.
            if phases.get('started') and writes_done < phases['write']:
                phases['overlapped'] = True
            write = (float(match.group(2)), COMPLETE.search(line))
            if writes_done in save_by_write:
                apply_write(save_by_write.pop(writes_done), *write)
            else:
                finished_writes[writes_done] = write
    meta['failed_saves'] = failures
    return sizes, meta


def read_stats(path):
    opener = gzip.open if path.name.endswith('.gz') else open
    frames = {}
    current = None
    with opener(path, 'rt', errors='replace') as stream:
        for line in stream:
            if line.startswith('Stats '):
                current = frames.setdefault(int(line.split()[-1]), {})
                continue
            if current is None:
                continue
            key, _, value = line.strip().rpartition('\t')
            try:
                current[key.strip()] = float(value)
            except ValueError:
                pass
    return frames


# A save that takes long enough renders loading screen frames while it serializes. The save itself runs in the
# luasyncupdate of a simulation frame that lasts as long as the save, and the frames it renders get the next frame
# numbers. The stats keep at most 25 frames per simulation frame, so dropped rows count by their missing numbers.
def assign_loading_frames(saves, frames):
    simulation = sorted(
        (number, frame['luasyncupdate_time_taken'] * 1000)
        for number, frame in frames.items()
        if 'luasyncupdate_time_taken' in frame
    )
    numbers = [number for number, _ in simulation]
    last = max(frames) + 1

    # Rows past the 25 kept frames are written without values. The first nested frame is the screenshot's, the
    # rendering time only covers the rows that kept their values.
    def count(first, following):
        nested = [frames.get(n, {}) for n in range(first + 1, following)]
        loading = [frame for frame in nested if frame.get('Loading') == 1]
        dropped = sum(1 for frame in nested if not frame)
        if nested and not nested[0]:
            dropped -= 1
        rendering = sum(frame.get('Rendering traversals time taken', 0.0) * 1000 for frame in loading)
        return len(loading) + dropped, rendering

    ordered = sorted(saves, key=lambda value: value['start'])
    anchored = set()
    position = 0
    for save in ordered:
        save['loading_frames'] = None
        save['loading_render_ms'] = None
        for i in range(position, len(simulation)):
            # The save's frame also runs the Lua around the call: 0.4-1.8 ms on CI runners.
            if 0 <= simulation[i][1] - save['blocked_ms'] <= 5:
                following = numbers[i + 1] if i + 1 < len(numbers) else last
                save['loading_frames'], save['loading_render_ms'] = count(numbers[i], following)
                anchored.add(numbers[i])
                position = i + 1
                break
    # When a save's own row was dropped too, the gap between the simulation frames around it is longer than the
    # stats keep. Loading a game leaves such gaps as well, so take the consecutive gaps spaced like the saves.
    rest = [save for save in ordered if save['loading_frames'] is None]
    gaps = [
        (numbers[i], numbers[i + 1])
        for i in range(len(numbers) - 1)
        if numbers[i + 1] - numbers[i] > 25 and numbers[i] not in anchored and 'Reference time' in frames[numbers[i]]
    ]
    if not rest or len(gaps) < len(rest):
        return
    starts = [save['start'] - rest[0]['start'] for save in rest]

    def mismatch(j):
        base = frames[gaps[j][0]]['Reference time']
        return max(abs(frames[gaps[j + m][0]]['Reference time'] - base - starts[m]) for m in range(len(rest)))

    best = min(range(len(gaps) - len(rest) + 1), key=mismatch)
    # The last frames before a long save are reported after it and dropped too, so a gap may start a few frames early.
    if mismatch(best) > 0.35:
        return
    for save, (first, following) in zip(rest, gaps[best : best + len(rest)], strict=True):
        save['loading_frames'], save['loading_render_ms'] = count(first, following)


def read_filesystem(path):
    try:
        result = subprocess.run(['stat', '-f', '-c', '%T', str(path)], capture_output=True, text=True, check=True)
        return result.stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return None


def read_cpu():
    try:
        for line in pathlib.Path('/proc/cpuinfo').read_text().splitlines():
            if line.startswith('model name'):
                return line.split(':', 1)[1].strip()
    except OSError:
        pass
    return platform.processor() or None


def read_run(label, workdir, skip):
    logs = sorted(workdir.glob('save.*.log'))
    logs = [path for path in logs if not path.name.endswith('.osg_stats.log')]
    if not logs:
        raise click.ClickException(f'no save.*.log in {workdir}')
    sizes, meta = read_log(path=logs[-1], skip=skip)
    stats = sorted(workdir.glob('save.*.osg_stats.log*'))
    if stats:
        frames = read_stats(stats[-1])
        all_saves = [save for size in sizes.values() for save in size['saves']]
        assign_loading_frames(all_saves, frames)
        # With software rendering a process keeps a fast or a slow frame time for its whole life, and the screenshot
        # in the first interval follows it.
        ordinary = [
            frame['Frame duration'] * 1000
            for frame in frames.values()
            if 'Frame duration' in frame and frame.get('luasyncupdate_time_taken', 1) < 0.005
        ]
        meta['frame_ms'] = statistics.median(ordinary) if ordinary else None
    for size in sizes.values():
        size['saves'] = [save for save in size['saves'] if save['index'] >= skip]
    settings = workdir / 'save' / 'settings.cfg'
    if settings.is_file():
        text = settings.read_text()
        width = re.search(r'resolution x = (\d+)', text)
        height = re.search(r'resolution y = (\d+)', text)
        if width and height:
            meta['resolution'] = f'{width.group(1)}x{height.group(1)}'
    meta['filesystem'] = read_filesystem(workdir)
    saves = {}
    for path in (workdir / 'save' / 'userdata' / 'saves').glob(f'*/save_benchmark_*{PROFILE_SUFFIX}'):
        saves[path.name.removesuffix(PROFILE_SUFFIX).removeprefix('save_benchmark_').replace('_', ' ')] = path
    for path in (workdir / 'save' / 'userdata' / 'saves').glob('*/save_benchmark_*.omwsave'):
        saves[path.stem.removeprefix('save_benchmark_').replace('_', ' ')] = path
    return {'label': label, 'workdir': str(workdir), 'meta': meta, 'sizes': sizes, 'save_files': saves}


def size_order(name):
    return tuple(float(number) for number in re.findall(r'\d+(?:\.\d+)?', name))


def build_report(runs):
    labels = list(dict.fromkeys(run['label'] for run in runs))
    names = sorted({name for run in runs for name in run['sizes']}, key=size_order)
    results = {}
    problems = [
        f'{run["workdir"]}: {run["meta"]["failed_saves"]} failed saves' for run in runs if run['meta']['failed_saves']
    ]
    warnings = []
    for name in names:
        per_label = {}
        for label in labels:
            label_runs = [run for run in runs if run['label'] == label and name in run['sizes']]
            if not label_runs:
                continue
            saves = [save for run in label_runs for save in run['sizes'][name]['saves']]
            entry = {
                metric: describe([save[metric] for save in saves if save.get(metric) is not None])
                for metric in METRICS + OUTCOMES
            }
            entry['unattributed_saves'] = sum(1 for save in saves if save.get('loading_frames') is None)
            entry['overlapped_saves'] = sum(1 for save in saves if save['overlapped'])
            entry['runs'] = {
                metric: [
                    describe([s[metric] for s in run['sizes'][name]['saves'] if metric in s]) for run in label_runs
                ]
                for metric in PER_RUN + OUTCOMES
            }
            entry['generate_ms'] = describe(
                [run['sizes'][name]['generate']['ms'] for run in label_runs if run['sizes'][name]['generate']]
            )
            profiles = [load_save_profile(run['save_files'][name]) for run in label_runs if name in run['save_files']]
            if profiles:
                entry['save'] = profiles[0]
                entry['cell_bytes'] = sorted({profile['cell_bytes'] for profile in profiles})
            per_label[label] = entry
        # Runs of one binary differ by more than their saves do (the state of the runner during a run), so the
        # uncertainty of a difference comes from the spread of the medians per run, pooled over the labels.
        between_runs = {}
        for metric in PER_RUN + OUTCOMES:
            squares = 0.0
            freedom = 0
            for entry in per_label.values():
                medians = [value['median'] for value in entry['runs'][metric] if value]
                if len(medians) > 1:
                    mean = statistics.mean(medians)
                    squares += sum((value - mean) ** 2 for value in medians)
                    freedom += len(medians) - 1
            between_runs[metric] = (squares / freedom) ** 0.5 if freedom else None
        first_entry = per_label.get(labels[0])
        for label, entry in per_label.items():
            entry['difference_se'] = {}
            if first_entry is None or label == labels[0]:
                continue
            entry['difference'] = {}
            for metric in PER_RUN + OUTCOMES:
                medians = [value['median'] for value in entry['runs'][metric] if value]
                base_medians = [value['median'] for value in first_entry['runs'][metric] if value]
                if medians and base_medians:
                    entry['difference'][metric] = statistics.mean(medians) - statistics.mean(base_medians)
                count = len([value for value in entry['runs'][metric] if value])
                base = len([value for value in first_entry['runs'][metric] if value])
                if between_runs[metric] is not None and count and base:
                    entry['difference_se'][metric] = between_runs[metric] * (1 / count + 1 / base) ** 0.5
        cell_bytes = {value for entry in per_label.values() for value in entry.get('cell_bytes', [])}
        if len(cell_bytes) > 1:
            # Expected only when a change alters the cell state format on purpose.
            warnings.append(f'{name}: the saved cell states differ between runs: {sorted(cell_bytes)} bytes')
        results[name] = per_label
    return {
        'meta': {'cpu': read_cpu(), 'os': platform.platform()},
        'runs': [
            {'label': run['label'], 'workdir': run['workdir'], 'meta': run['meta'], 'sizes': list(run['sizes'])}
            for run in runs
        ],
        'labels': labels,
        'results': results,
        'problems': problems,
        'warnings': warnings,
    }


def format_value(value, statistic='median'):
    return '-' if value is None else f'{value[statistic]:.2f}'


def format_meta(value):
    if value is None:
        return '-'
    if isinstance(value, float):
        return f'{value:.2f}'
    return value


def print_table(header, rows):
    termtables.print(rows, header=header, style=termtables.styles.markdown)
    click.echo()


def print_report(report):
    click.echo(f'cpu: {format_meta(report["meta"]["cpu"])}, os: {format_meta(report["meta"]["os"])}')
    click.echo()
    keys = list(dict.fromkeys(key for run in report['runs'] for key in run['meta']))
    print_table(
        header=['label', 'workdir', *keys],
        rows=[
            [run['label'], run['workdir'], *(format_meta(run['meta'].get(key)) for key in keys)]
            for run in report['runs']
        ],
    )
    first = report['labels'][0]

    def metric_rows(metrics):
        rows = []
        for name, per_label in report['results'].items():
            for label, entry in per_label.items():
                blocked = entry['blocked_ms']
                mib = entry['save']['file_bytes'] / 1048576 if 'save' in entry else 0
                row = [name, label, f'{mib:.2f}', blocked['n'] if blocked else 0]
                for metric in metrics:
                    if metric in SHOWN_AS_MAX:
                        row.append(format_value(entry[metric], 'max'))
                        continue
                    value = format_value(entry[metric])
                    difference = entry.get('difference', {}).get(metric)
                    if label != first and difference is not None:
                        se = entry.get('difference_se', {}).get(metric)
                        value += f' ({difference:+.1f}' + (f' ± {se:.1f})' if se is not None else ')')
                    row.append(value)
                rows.append(row)
        return rows

    print_table(header=['size', 'label', 'MiB', 'saves', *SHOWN], rows=metric_rows(SHOWN))
    shown_outcomes = [
        metric
        for metric in OUTCOMES
        if any(entry[metric] for per_label in report['results'].values() for entry in per_label.values())
    ]
    if shown_outcomes:
        click.echo(
            'Outcomes: the saving frame and the one after it against the median of the frames recorded before the save,'
        )
        click.echo('the engine share without the Lua onSave handlers, waits, the time until the file is complete, the')
        click.echo('peak RSS over the RSS at the request (Linux), the main thread CPU time of the save (Linux):')
        click.echo()
        print_table(
            header=['size', 'label', 'MiB', 'saves', *(f'{m}_max' if m in SHOWN_AS_MAX else m for m in shown_outcomes)],
            rows=metric_rows(shown_outcomes),
        )
    click.echo('Values are medians of all saves; differences are of the means of the medians per run against the first')
    click.echo('label, ± their standard error from the spread of the medians per run; within two of those is noise.')
    click.echo()
    for name, per_label in report['results'].items():
        for label, entry in per_label.items():
            if entry.get('unattributed_saves'):
                click.echo(f'{name} {label}: loading frames of {entry["unattributed_saves"]} saves not attributed')
            if entry['overlapped_saves']:
                click.echo(f'{name} {label}: the previous write finished during {entry["overlapped_saves"]} saves')
    click.echo('Medians per run:')
    click.echo()
    rows = []
    for name, per_label in report['results'].items():
        for label, entry in per_label.items():
            frames = ' '.join(
                f'{run["meta"]["frame_ms"]:.1f}' if run['meta'].get('frame_ms') else '-'
                for run in report['runs']
                if run['label'] == label and name in run['sizes']
            )
            rows.append(
                [name, label, frames]
                + [' '.join(format_value(value) for value in entry['runs'][metric]) for metric in PER_RUN]
            )
    print_table(header=['size', 'label', 'frame_ms', *PER_RUN], rows=rows)
    for warning in report['warnings']:
        click.echo(f'WARNING: {warning}')
    for problem in report['problems']:
        click.echo(f'PROBLEM: {problem}')


@click.command(
    help='RUNS are LABEL=WORKDIR pairs, WORKDIR is the --workdir of scripts/integration_tests.py. Runs with the same '
    'label are pooled, the first label is the baseline for differences. Exits with 1 when a save failed; warns when the '
    'saved cell states differ between runs.'
)
@click.argument('runs', nargs=-1, required=True)
@click.option('--json', 'json_path', type=click.Path(dir_okay=False, path_type=pathlib.Path), help='Write the report.')
@click.option('--skip', default=1, show_default=True, help='Leading saves of every size to exclude.')
def main(runs, json_path, skip):
    parsed = []
    for value in runs:
        label, separator, workdir = value.partition('=')
        if not separator:
            label, workdir = 'run', value
        parsed.append(read_run(label=label, workdir=pathlib.Path(workdir), skip=skip))
    report = build_report(parsed)
    print_report(report)
    if json_path is not None:
        json_path.write_text(json.dumps(report, indent=2))
    if report['problems']:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
