#!/usr/bin/env python3
# Results of the runs of run_benchmark.sh, read from <output>/<name>/<variant>/<label>/{run.txt,openmw.log,stats.log,
# perf_*.data}.
#
# timing: per run and per build, from the scenario's own measurements in openmw.log (Lua real time deltas per phase,
#         exact phase boundaries) and from the OSG stats file (Object Chunk Count = paging cache size; Frame duration of
#         the blacklist phase folded by frame index modulo the batch period, so the batch frames stand out without
#         knowing the offset between Lua and OSG frame numbers).
# perf:   share of main-thread samples (--tid = pid of openmw from openmw_pid.txt) in the functions of interest, from
#         `perf report --children`; the full report of each perf file is written next to it as perf_<phase>_report.txt
#         (reused if present).
# Only runs with valid=1 are used unless --include_invalid.

import pathlib
import re
import statistics
import subprocess

import click

DT_RE = re.compile(
    r'issue_7610 dt_summary phase=(?P<phase>\S+) frames=(?P<frames>\d+) mean_ms=(?P<mean>[\d.]+)'
    r' median_ms=(?P<median>[\d.]+) p95_ms=(?P<p95>[\d.]+) p99_ms=(?P<p99>[\d.]+) max_ms=(?P<max>[\d.]+)'
    r' sum_s=(?P<sum>[\d.]+)'
)
PHASE_END_RE = re.compile(r'issue_7610 phase_end phase=(?P<phase>\S+) frames=(?P<frames>\d+) real_s=(?P<real>[\d.]+)')
STATICS_RE = re.compile(r'issue_7610 blacklist_statics count=(?P<count>\d+)')

SYMBOLS = [
    'MWRender::ObjectPaging::blacklistObject',
    'MWRender::RenderingManager::pagingBlacklistObject',
    'MWRender::getContainingActiveGridChunks',
    'removeObjectsFromCache',
    'CollectIntersecting',
    'MWRender::ObjectPaging::enableObject',
    'MWRender::ObjectPaging::getPagedRefnums',
    'MWWorld::Scene::changeCellGrid',
    'MWWorld::World::scaleObject',
]


def read_run_info(path):
    info = {}
    for line in path.read_text().splitlines():
        key, sep, value = line.partition('=')
        if sep:
            info[key.strip()] = value.strip()
    return info


def read_stats(path, keys):
    # Per-frame dicts with the requested keys, a key missing from a frame is absent.
    frames = []
    current = None
    for line in path.read_text(errors='replace').splitlines():
        if line.startswith('Stats Viewer FrameNumber'):
            current = {}
            frames.append(current)
        elif current is not None and line.startswith('    ') and '\t' in line:
            name, value = line.strip().split('\t', 1)
            if name in keys:
                current[name] = float(value)
    return frames


def runs(output, versions, variant, label_prefix, include_invalid):
    for version in versions:
        for run in sorted((output / version / variant).glob(f'{label_prefix}*')):
            info_path = run / 'run.txt'
            if not info_path.exists():
                continue
            info = read_run_info(info_path)
            if info.get('valid') != '1' and not include_invalid:
                continue
            yield version, run, info


def scenario_value(info, name, default):
    match = re.search(rf'\b{name}=(\S+)', info.get('scenario', ''))
    return int(match.group(1)) if match else default


@click.group()
@click.option(
    '--output',
    default='issue_7610_output',
    show_default=True,
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    help='OUTPUT of run_benchmark.sh.',
)
@click.pass_context
def cli(ctx, output):
    ctx.obj = output


@cli.command()
@click.option('--variant', default='vd25_e600', show_default=True, help='Settings variant directory.')
@click.option('--label_prefix', default='', help='Only runs whose label starts with this prefix.')
@click.option('--include_invalid', is_flag=True, help='Also use runs without valid=1 (smoke runs etc.).')
@click.argument('versions', metavar='NAME...', nargs=-1, required=True)
@click.pass_obj
def timing(output, variant, label_prefix, include_invalid, versions):
    columns = [
        'version',
        'label',
        'chunks',
        'statics',
        'travel_s',
        'travel_mean',
        'travel_p99',
        'still_mean',
        'blacklist_mean',
        'batch+0',
        'batch+1',
        'batch+2',
        'osg_batch_excess',
        'cpu_temp',
    ]
    print(f'variant {variant}; times in ms unless _s; batch+k = Lua real time delta k frames after a batch;')
    print('osg_batch_excess = mean Frame duration of the slowest slot (mod period) minus median of the other slots')
    print()
    print('| ' + ' | '.join(columns) + ' |')
    print('|' + '---|' * len(columns))
    per_version = {}
    for version, run, info in runs(output, versions, variant, label_prefix, include_invalid):
        log = (run / 'openmw.log').read_text(errors='replace')
        dt = {m['phase']: m for m in DT_RE.finditer(log)}
        ends = {m['phase']: m for m in PHASE_END_RE.finditer(log)}
        statics = STATICS_RE.search(log)
        period = scenario_value(info, 'period', 20)
        batches = scenario_value(info, 'batches', 100)
        blacklist_frames = period * (batches + 2)
        chunks = '?'
        excess = None
        stats_path = run / 'stats.log'
        if stats_path.exists():
            frames = read_stats(stats_path, {'Frame duration', 'Object Chunk Count'})
            window = frames[len(frames) - blacklist_frames + period : len(frames) - 5]
            counts = [f['Object Chunk Count'] for f in window if 'Object Chunk Count' in f]
            if counts:
                chunks = f'{int(counts[0])}'
            slots = [[] for _ in range(period)]
            for i, f in enumerate(window):
                if 'Frame duration' in f:
                    slots[i % period].append(f['Frame duration'])
            means = [statistics.fmean(s) for s in slots if s]
            if len(means) == period:
                worst = max(range(period), key=lambda i: means[i])
                others = [means[i] for i in range(period) if i != worst]
                excess = (means[worst] - statistics.median(others)) * 1000

        def get(phase, field, dt=dt):
            m = dt.get(phase)
            return float(m[field]) if m else float('nan')

        row = {
            'version': version,
            'label': run.name,
            'chunks': chunks,
            'statics': statics['count'] if statics else '?',
            'travel_s': float(ends['travel']['real']) if 'travel' in ends else float('nan'),
            'travel_mean': get('travel', 'mean'),
            'travel_p99': get('travel', 'p99'),
            'still_mean': get('still', 'mean'),
            'blacklist_mean': get('blacklist', 'mean'),
            'batch+0': get('blacklist_batch+0', 'mean'),
            'batch+1': get('blacklist_batch+1', 'mean'),
            'batch+2': get('blacklist_batch+2', 'mean'),
            'osg_batch_excess': excess if excess is not None else float('nan'),
            'cpu_temp': f'{info.get("cpu_temp_start", "?")}→{info.get("cpu_temp_end", "?")}',
        }
        per_version.setdefault(version, []).append(row)
        print('| ' + ' | '.join(f'{row[c]:.2f}' if isinstance(row[c], float) else str(row[c]) for c in columns) + ' |')
    print()
    numeric = columns[4:13]
    print('Median over runs')
    print()
    print('| version | runs | ' + ' | '.join(numeric) + ' |')
    print('|' + '---|' * (len(numeric) + 2))
    for version, rows in per_version.items():
        values = [statistics.median(r[c] for r in rows) for c in numeric]
        print(f'| {version} | {len(rows)} | ' + ' | '.join(f'{v:.2f}' for v in values) + ' |')


def perf_report(data, tid):
    report = data.with_name(data.stem + '_report.txt')
    if not report.exists() or report.stat().st_mtime < data.stat().st_mtime:
        with report.open('w') as output:
            subprocess.run(
                [
                    'perf',
                    'report',
                    '--input',
                    str(data),
                    '--children',
                    '--sort',
                    'symbol',
                    '--stdio',
                    '-g',
                    'none',
                    '--percent-limit',
                    '0.01',
                    '--tid',
                    str(tid),
                ],
                stdout=output,
                stderr=subprocess.DEVNULL,
                check=True,
            )
    return report.read_text(errors='replace')


@cli.command()
@click.option('--variant', default='vd25_e600', show_default=True, help='Settings variant directory.')
@click.option('--label_prefix', default='', help='Only runs whose label starts with this prefix.')
@click.option('--include_invalid', is_flag=True, help='Also use runs without valid=1 (smoke runs etc.).')
@click.argument('versions', metavar='NAME...', nargs=-1, required=True)
@click.pass_obj
def perf(output, variant, label_prefix, include_invalid, versions):
    print(f'variant {variant}; main thread only; children% / self% of all samples of the phase')
    print()
    print('| version | label | phase | samples | symbol | children % | self % |')
    print('|---|---|---|---|---|---|---|')
    for version, run, _ in runs(output, versions, variant, label_prefix, include_invalid):
        for data in sorted(run.glob('perf_*.data')):
            phase = data.stem.removeprefix('perf_')
            text = perf_report(data, (run / 'openmw_pid.txt').read_text().strip())
            samples = re.search(r'# Samples: (\S+)', text)
            for symbol in SYMBOLS:
                children = self_ = 0.0
                for line in text.splitlines():
                    match = re.match(r'\s+([\d.]+)%\s+([\d.]+)%\s+\[\.\]\s+(.*)', line)
                    if match and symbol in match.group(3):
                        children += float(match.group(1))
                        self_ += float(match.group(2))
                        if 'CollectIntersecting' not in symbol and 'removeObjectsFromCache' not in symbol:
                            break
                print(
                    f'| {version} | {run.name} | {phase} | {samples.group(1) if samples else "?"} | {symbol}'
                    f' | {children:.2f} | {self_:.2f} |'
                )


if __name__ == '__main__':
    cli()
