#!/usr/bin/env python3
# Frame time statistics of the still phase of the runs of run_benchmark.sh, read from
# <output>/<name>/<variant>/<label>/{run.txt,stats.log}. The scenario quits right after the still phase (3000 frames),
# so the still phase is the last 3000 frames of the OSG stats file; frames [N - 2950, N - 10) are used to skip the
# phase transitions. Only runs with valid=1 are used unless --include_invalid.

import pathlib
import statistics

import click


def read_run_info(path):
    info = {}
    for line in path.read_text().splitlines():
        key, sep, value = line.partition('=')
        if sep:
            info[key.strip()] = value.strip()
    return info


def read_frame_durations(path, key):
    values = []
    current = None
    for line in path.read_text().splitlines():
        if line.startswith('Stats Viewer FrameNumber'):
            if current is not None:
                values.append(current)
            current = None
        elif line.startswith('    ') and '\t' in line:
            name, value = line.strip().split('\t', 1)
            if name == key:
                current = float(value)
    if current is not None:
        values.append(current)
    return values


def percentile(sorted_values, q):
    index = min(len(sorted_values) - 1, int(round(q * (len(sorted_values) - 1))))
    return sorted_values[index]


def summarize(values):
    ordered = sorted(values)
    mean = statistics.fmean(values)
    return {
        'frames': len(values),
        'median_ms': statistics.median(values) * 1000,
        'mean_ms': mean * 1000,
        'p95_ms': percentile(ordered, 0.95) * 1000,
        'p99_ms': percentile(ordered, 0.99) * 1000,
        'fps_mean': 1 / mean,
    }


@click.command()
@click.option(
    '--output',
    default='issue_9401_output',
    show_default=True,
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    help='OUTPUT of run_benchmark.sh.',
)
@click.option('--variant', default='vd25', show_default=True, help='Settings variant directory.')
@click.option('--label_prefix', default='', help='Only runs whose label starts with this prefix.')
@click.option('--key', default='Frame duration', show_default=True, help='OSG stats key to analyze.')
@click.option('--still_frames', default=3000, show_default=True, help='Length of the still phase in frames.')
@click.option('--include_invalid', is_flag=True, help='Also use runs without valid=1 (smoke runs etc.).')
@click.argument('versions', metavar='NAME...', nargs=-1, required=True)
def main(output, variant, label_prefix, key, still_frames, include_invalid, versions):
    columns = [
        'version',
        'label',
        'frames',
        'median_ms',
        'mean_ms',
        'p95_ms',
        'p99_ms',
        'fps_mean',
        'cpu_temp',
        'gpu_still',
    ]
    print('| ' + ' | '.join(columns) + ' |')
    print('|' + '---|' * len(columns))
    per_version = {}
    for version in versions:
        for run in sorted((output / version / variant).glob(f'{label_prefix}*')):
            info_path = run / 'run.txt'
            stats_path = run / 'stats.log'
            if not info_path.exists() or not stats_path.exists():
                continue
            info = read_run_info(info_path)
            if info.get('valid') != '1' and not include_invalid:
                continue
            durations = read_frame_durations(stats_path, key)
            still = durations[len(durations) - still_frames + 50 : len(durations) - 10]
            if not still:
                continue
            summary = summarize(still)
            per_version.setdefault(version, []).append(still)
            row = [version, run.name] + [
                f'{summary[c]:.2f}' if isinstance(summary[c], float) else str(summary[c]) for c in columns[2:8]
            ]
            row += [f'{info.get("cpu_temp_start", "?")}→{info.get("cpu_temp_end", "?")}', info.get('gpu_still', '?')]
            print('| ' + ' | '.join(row) + ' |')
    print()
    print('| version | runs | frames | median_ms | mean_ms | p95_ms | p99_ms | fps_mean | median of run medians_ms |')
    print('|---|---|---|---|---|---|---|---|---|')
    for version, runs in per_version.items():
        summary = summarize([v for run in runs for v in run])
        run_medians = [statistics.median(run) * 1000 for run in runs]
        print(
            f'| {version} | {len(runs)} | {summary["frames"]} | {summary["median_ms"]:.2f} | {summary["mean_ms"]:.2f}'
            f' | {summary["p95_ms"]:.2f} | {summary["p99_ms"]:.2f} | {summary["fps_mean"]:.1f}'
            f' | {statistics.median(run_medians):.2f} |'
        )


if __name__ == '__main__':
    main()
