#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["click", "termtables"]
# ///

import gzip
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

import click
import save_benchmark_report

HERE = pathlib.Path(__file__).resolve().parent
# integration_tests.py names the logs after the suite directory and the report reads them by that name.
SUITE_NAME = 'save'
EXAMPLE_SUITE_URL = 'https://gitlab.com/OpenMW/example-suite.git'
SIZES = ('1', '4', '16', '64')
EXAMPLE_SUITE_DATA = ('game_template', 'example_animated_creature', 'the_hub', 'example_static_props')
PACKAGE_SOURCE = re.compile(r'(?P<project>[\w.-]+(?:/[\w.-]+)+)@(?P<commit>[0-9a-fA-F]{7,40})')


def run_python(script, *args, check=True):
    return subprocess.run([sys.executable, str(script), *(str(v) for v in args)], check=check).returncode


def read_example_suite_revision(openmw):
    path = openmw / '.gitlab-ci.yml'
    if not path.is_file():
        return None
    match = re.search(r'EXAMPLE_SUITE_REVISION:\s*(\w+)', path.read_text(encoding='utf-8'))
    return match.group(1) if match else None


def fetch_example_suite(path, revision):
    if path.is_dir():
        return
    if revision is None:
        raise click.ClickException('no example-suite revision: pass --example_suite_revision')
    path.mkdir(parents=True)

    def git(*args):
        subprocess.run(['git', *args], cwd=path, check=True)

    git('init')
    git('lfs', 'install', '--local')
    git('remote', 'add', 'origin', EXAMPLE_SUITE_URL)
    git('fetch', '--depth=1', 'origin', revision)
    git('checkout', 'FETCH_HEAD')


def find_binary(path):
    if path.is_file():
        return path
    if path.is_dir():
        found = shutil.which('openmw', path=str(path))
        # Older Pythons on some systems also look into the current directory.
        if found is not None and pathlib.Path(found).resolve().parent == path.resolve():
            return pathlib.Path(found)
    return None


def download_package(source, packages, job, package):
    match = PACKAGE_SOURCE.fullmatch(source)
    destination = packages / f'{match["project"].replace("/", "_")}_{match["commit"]}_{job}'
    if find_binary(destination) is None:
        run_python(
            HERE / 'download_openmw_package.py',
            destination,
            '--project',
            match['project'],
            '--commit',
            match['commit'],
            '--job',
            job,
            '--package',
            package,
            '--max_commits',
            1,
            '--no_fallback',
        )
    return destination


def resolve_binary(source, packages, job, package):
    path = pathlib.Path(source)
    if not path.exists() and PACKAGE_SOURCE.fullmatch(source):
        path = download_package(source=source, packages=packages, job=job, package=package)
    binary = find_binary(path)
    if binary is None:
        raise click.ClickException(f'no openmw binary in {source}')
    return binary.resolve()


def parse_binaries(values):
    binaries = []
    for value in values:
        label, separator, source = value.partition('=')
        if not separator or not label or not source:
            raise click.BadParameter(f'expected LABEL=SOURCE, got {value!r}', param_hint='--binary')
        if any(label == existing for existing, _ in binaries):
            raise click.BadParameter(f'duplicate label {label!r}', param_hint='--binary')
        binaries.append((label, source))
    return binaries


def parse_saves(values):
    saves = {}
    for value in values:
        size, separator, count = value.partition('=')
        if not separator or size not in SIZES or not count.isdigit() or int(count) < 1:
            raise click.BadParameter(
                f'expected SIZE=COUNT with SIZE one of {", ".join(SIZES)}, got {value!r}', param_hint='--saves'
            )
        saves[size] = int(count)
    return saves


# The parameters of the Lua tests, read by them like testing_util reads the test_config.lua of integration_tests.py.
def write_config(path, saves, repeated_saves, frames_before, batch, pause, repeat_pause):
    fields = []
    if saves:
        fields.append('saves = { ' + ', '.join(f'["{size} MiB"] = {count}' for size, count in saves.items()) + ' }')
    for name, value in (('repeatedSaves', repeated_saves), ('framesBefore', frames_before), ('batch', batch)):
        if value is not None:
            fields.append(f'{name} = {value}')
    for name, value in (('pause', pause), ('repeatPause', repeat_pause)):
        if value:
            fields.append(f'{name} = {{ seconds = {value[0]!r}, perMiB = {value[1]!r} }}')
    path.write_text(f'return {{ {", ".join(fields)} }}\n')


# The report needs only the profile of every save, and the saves of a binary-run take about 0.7 GB; the report reads
# the frame stats compressed.
def compact_run(workdir):
    for path in workdir.glob('save/userdata/saves/*/save_benchmark_*.omwsave'):
        profile = save_benchmark_report.read_save_profile(path)
        path.with_name(path.stem + save_benchmark_report.PROFILE_SUFFIX).write_text(json.dumps(profile))
        path.unlink()
    for path in workdir.glob('save.*.osg_stats.log'):
        with open(path, 'rb') as source, gzip.open(path.with_name(path.name + '.gz'), 'wb') as destination:
            shutil.copyfileobj(source, destination)
        path.unlink()


def parse_settings(values):
    settings = {}
    for value in values:
        category, colon, rest = value.partition(':')
        name, equals, setting = rest.partition('=')
        if not colon or not equals or not category or not name.strip():
            raise click.BadParameter(f'expected CATEGORY:NAME=VALUE, got {value!r}', param_hint='--setting')
        settings.setdefault(category, []).append((name.strip(), setting.strip()))
    return settings


# The suite directory: openmw.cfg with the data directory of the mod as an absolute path, so only the mod files are in
# the VFS, and settings.cfg with the extra settings appended. openmw.cfg quotes a path and escapes & and " with &.
def make_suite(output, settings):
    suite = output / 'suite' / SUITE_NAME
    suite.mkdir(parents=True)
    data = str(HERE / 'data').replace('&', '&&').replace('"', '&"')
    config = (HERE / 'openmw.cfg').read_text().splitlines()
    if config.count('data=data') != 1:
        raise click.ClickException(f'{HERE / "openmw.cfg"} has to have one data=data line')
    (suite / 'openmw.cfg').write_text(
        '\n'.join(f'data="{data}"' if line == 'data=data' else line for line in config) + '\n'
    )
    lines = [(HERE / 'settings.cfg').read_text().rstrip('\n'), '']
    for category, values in settings.items():
        lines.append(f'[{category}]')
        lines.extend(f'{name} = {value}' for name, value in values)
        lines.append('')
    (suite / 'settings.cfg').write_text('\n'.join(lines))
    return suite


@click.command(
    help='Runs the save benchmark suite (openmw.cfg, settings.cfg and data next to this script) with every binary, '
    'in the given order and reversed in every second round, then writes the report of save_benchmark_report.py, where the first label is the '
    'baseline. A SOURCE is the openmw binary, a directory with it, or PROJECT@COMMIT for the package that the '
    'push pipeline of COMMIT built in --job, downloaded into --packages. Needs a display: on a headless Linux machine '
    'run it under xvfb-run.'
)
@click.option(
    '--binary',
    'binary_values',
    multiple=True,
    required=True,
    envvar='SAVE_BENCHMARK_BINARIES',
    metavar='LABEL=SOURCE',
    help='A binary to measure; the first one is the baseline. Repeatable.',
)
@click.option(
    '--rounds',
    type=click.IntRange(min=1),
    default=1,
    show_default=True,
    envvar='SAVE_BENCHMARK_ROUNDS',
    help='Runs of every binary. The report gives the error of a difference only with two or more.',
)
@click.option(
    '--filter',
    'test_filter',
    default='^save benchmark ',
    show_default=True,
    envvar='SAVE_BENCHMARK_FILTER',
    help='Lua pattern selecting the tests, one per size, e.g. "^save benchmark 64 MiB$".',
)
@click.option(
    '--output',
    default='save_benchmark_output',
    show_default=True,
    envvar='SAVE_BENCHMARK_OUTPUT',
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    help='Replaced by every run.',
)
@click.option(
    '--openmw',
    default='.',
    show_default=True,
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    help='OpenMW source checkout with scripts/integration_tests.py and the testing_util Lua module.',
)
@click.option(
    '--example_suite',
    default='example-suite',
    show_default=True,
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    help='Cloned with git and git-lfs when missing.',
)
@click.option(
    '--example_suite_revision',
    envvar='EXAMPLE_SUITE_REVISION',
    help='[default: EXAMPLE_SUITE_REVISION of .gitlab-ci.yml]',
)
@click.option(
    '--packages',
    default='save_benchmark_packages',
    show_default=True,
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    help='Downloaded packages, kept between runs.',
)
@click.option(
    '--job', default='Almalinux_Generic', show_default=True, help='CI job whose artifacts hold the downloaded packages.'
)
@click.option(
    '--package',
    default='build/OpenMW*.tar.xz',
    show_default=True,
    help='Glob of the package files in the artifacts of --job, .tar.* or .zip.',
)
@click.option('--resolution', default='1920x1080', show_default=True, help='Window resolution as WIDTHxHEIGHT.')
@click.option(
    '--setting',
    'setting_values',
    multiple=True,
    metavar='CATEGORY:NAME=VALUE',
    help="A setting added to the suite's settings.cfg, which must not have it already. Repeatable.",
)
@click.option(
    '--saves',
    'saves_values',
    multiple=True,
    metavar='SIZE=COUNT',
    help='Timed saves of the save benchmark tests of SIZE MiB, after the first, untimed one. Repeatable. '
    '[default: 1=30, 4=30, 16=20, 64=15]',
)
@click.option(
    '--repeated_saves',
    type=click.IntRange(min=1),
    help='Timed saves per interval of the repeated saves tests. [default: 10]',
)
@click.option(
    '--frames_before',
    type=click.IntRange(min=2),
    help='Frames recorded before every timed save, the median of their intervals is the ordinary frame. [default: 10]',
)
@click.option(
    '--pause',
    type=(click.FloatRange(min=0), click.FloatRange(min=0)),
    default=None,
    metavar='SECONDS PER_MIB',
    help='Pause after every save of the save benchmark tests, SECONDS plus PER_MIB per MiB of the test size, for the '
    'previous write to finish. A slow disk needs more for its writeback, e.g. 0.5 0.03. [default: 0.1 0.005]',
)
@click.option(
    '--repeat_pause',
    type=(click.FloatRange(min=0), click.FloatRange(min=0)),
    default=None,
    metavar='SECONDS PER_MIB',
    help='Pause before every interval of the repeated saves tests, like --pause; e.g. 2 0.05 for a slow disk. '
    '[default: 0.25 0.005]',
)
@click.option(
    '--batch',
    type=click.IntRange(min=1),
    help='Objects the generator places or sets up per frame. About 3900 and more need a higher Lua memory limit than '
    'the 256 MiB that integration_tests.py sets. [default: 3000]',
)
@click.option(
    '--list',
    'list_only',
    is_flag=True,
    help='Print the tests the filter selects, listed by the first binary, and the order of the runs instead of '
    'running them.',
)
def main(
    binary_values,
    rounds,
    test_filter,
    output,
    openmw,
    example_suite,
    example_suite_revision,
    packages,
    job,
    package,
    resolution,
    setting_values,
    saves_values,
    repeated_saves,
    frames_before,
    batch,
    pause,
    repeat_pause,
    list_only,
):
    binaries = parse_binaries(binary_values)
    settings = parse_settings(setting_values)
    saves = parse_saves(saves_values)
    integration_tests = openmw / 'scripts' / 'integration_tests.py'
    testing_util = openmw / 'scripts' / 'data' / 'integration_tests' / 'testing_util'
    if not integration_tests.is_file() or not testing_util.is_dir():
        raise click.ClickException(f'{openmw.resolve()} is not an OpenMW source checkout: pass --openmw')
    # Without it a crash on Linux waits for an answer to a debuginfod question instead of writing the backtrace.
    os.environ.setdefault('OPENMW_DEBUGINFOD', 'OFF')

    fetch_example_suite(path=example_suite, revision=example_suite_revision or read_example_suite_revision(openmw))
    resolved = [
        (label, resolve_binary(source=source, packages=packages, job=job, package=package))
        for label, source in binaries
    ]
    for label, binary in resolved:
        click.echo(f'{label}: {binary}')

    shutil.rmtree(output, ignore_errors=True)
    content = output / 'content'
    content.mkdir(parents=True)
    run_python(HERE / 'make_content.py', content / 'save_benchmark_content.omwaddon', '--example_suite', example_suite)
    write_config(
        path=content / 'save_benchmark_config.lua',
        saves=saves,
        repeated_saves=repeated_saves,
        frames_before=frames_before,
        batch=batch,
        pause=pause,
        repeat_pause=repeat_pause,
    )
    suite = make_suite(output, settings)

    data = [testing_util] + [example_suite / name / 'data' for name in EXAMPLE_SUITE_DATA] + [content]

    def run_suite(binary, workdir, *args):
        return run_python(
            integration_tests,
            '--omw',
            binary,
            '--workdir',
            workdir,
            '--config',
            example_suite,
            *(argument for path in data for argument in ('--data', path)),
            '--test_filter',
            test_filter,
            '--resolution',
            resolution,
            *args,
            suite,
            check=False,
        )

    # Alternating the order keeps a drift of the machine during the runs from favouring the binaries that run first.
    orders = [resolved if round_number % 2 == 1 else resolved[::-1] for round_number in range(1, rounds + 1)]

    if list_only:
        for round_number, order in enumerate(orders, start=1):
            click.echo(f'Round {round_number} of {rounds}: {" ".join(label for label, _ in order)}')
        click.echo(f'Tests of every run, listed by {resolved[0][0]}:')
        if run_suite(resolved[0][1], output / 'list', '--list_tests') != 0:
            raise click.ClickException('listing the tests failed')
        return

    runs = []
    failed = []
    for round_number, order in enumerate(orders, start=1):
        for label, binary in order:
            workdir = output / f'{label}_{round_number}'
            click.echo(f'Running {label}, round {round_number} of {rounds}', err=True)
            status = run_suite(binary, workdir)
            # A failed run fails the benchmark after the report of the others is written.
            if status != 0:
                failed.append(workdir.name)
            if any(not path.name.endswith('.osg_stats.log') for path in workdir.glob('save.*.log')):
                runs.append((label, workdir))
            compact_run(workdir)

    # The report takes the first label as the baseline, so its runs go first.
    first = binaries[0][0]
    ordered = [run for run in runs if run[0] == first] + [run for run in runs if run[0] != first]
    report_status = 1
    if ordered:
        report_status = run_python(
            HERE / 'save_benchmark_report.py',
            *(f'{label}={workdir}' for label, workdir in ordered),
            '--json',
            output / 'report.json',
            check=False,
        )

    if failed:
        raise click.ClickException(f'failed runs: {" ".join(failed)}')
    if report_status != 0:
        raise SystemExit(report_status)


if __name__ == '__main__':
    main()
