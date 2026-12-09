#!/usr/bin/env python3

import collections
import itertools
import json
import math
import os
import pathlib
import re
import shutil
import signal
import subprocess
import threading
import time

import click
import numpy
from PIL import Image

DATA = pathlib.Path(__file__).resolve().parent / 'data'
CONTENT = ('Morrowind.esm', 'first_person_depth_clear_check.omwscripts')
TIMEOUT = 120
GL_MESSAGE = re.compile(r'OpenGL (.+?) \[(.+?)\]: (.*)')
GL_RENDERER = re.compile(r'OpenGL Renderer: (.*)')
CHECK_STATE = re.compile(r'CHECK stance=(\S+) camera=(\S+)')


@click.command(
    help='Starts a new Morrowind game with openmw once per binary and value of [Video] antialiasing in a cell, readies '
    'the fists in first person, pauses the world with the HUD hidden and takes a screenshot. Prints the OpenGL messages '
    '(OPENMW_DEBUG_OPENGL=1) of each run and the PSNR of its screenshot from the one of the same binary with '
    'antialiasing 0, which has to be the first value. openmw runs in the display of this process.'
)
@click.option('--binary', 'binaries', multiple=True, required=True, help='LABEL=PATH of an openmw binary. Repeatable.')
@click.option(
    '--antialiasing',
    'antialiasings',
    type=int,
    multiple=True,
    default=(0, 1, 2, 4),
    show_default=True,
    help='Value of [Video] antialiasing. Repeatable.',
)
@click.option('--resolution', default='1280x720', show_default=True, help='Size of the game window.')
@click.option('--cell', default='Seyda Neen, Census and Excise Office', show_default=True, help='Cell to start in.')
@click.option(
    '--morrowind',
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    required=True,
    help='Morrowind installation: the directory with Morrowind.ini and Data Files.',
)
@click.option(
    '--iniimporter',
    type=click.Path(exists=True, dir_okay=False, path_type=pathlib.Path),
    required=True,
    help='openmw-iniimporter binary that imports the fallback values of Morrowind.ini.',
)
@click.option('--output', type=click.Path(file_okay=False, path_type=pathlib.Path), required=True)
def main(binaries, antialiasings, resolution, cell, morrowind, iniimporter, output):
    if antialiasings[0] != 0:
        raise click.BadParameter('the first value has to be 0', param_hint='--antialiasing')
    output = output.resolve()
    references = {}
    results = []
    for binary, antialiasing in itertools.product(binaries, antialiasings):
        label, _, path = binary.partition('=')
        work = output / label / f'aa{antialiasing}'
        shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True)
        result = run_one(
            binary=pathlib.Path(path).resolve(),
            morrowind=morrowind.resolve(),
            iniimporter=iniimporter.resolve(),
            cell=cell,
            resolution=resolution,
            antialiasing=antialiasing,
            work=work,
        )
        result.update(label=label, antialiasing=antialiasing, work=str(work))
        frame = work / 'frame.png'
        if frame.exists():
            if antialiasing == 0:
                references[label] = frame
            elif label in references:
                result['psnr_from_aa0'] = psnr(Image.open(frame), Image.open(references[label]))
        (work / 'result.json').write_text(json.dumps(result, indent=1))
        results.append(result)
        print(format_result(result), flush=True)
    (output / 'results.json').write_text(json.dumps(results, indent=1))
    renderers = sorted({v['renderer'] for v in results if v.get('renderer')})
    print(f'renderers: {renderers}')
    messages: collections.Counter[str] = collections.Counter()
    for result in results:
        messages.update(result['gl_messages'])
    for message, count in messages.most_common(20):
        print(f'{count:6} {message}')


def run_one(binary, morrowind, iniimporter, cell, resolution, antialiasing, work):
    config = work / 'config'
    config.mkdir()
    userdata = work / 'userdata'
    write_config(config=config, morrowind=morrowind, iniimporter=iniimporter, userdata=userdata)
    write_settings(path=config / 'settings.cfg', resolution=resolution, antialiasing=antialiasing)
    command = [binary, '--replace=config', '--config', config, '--no-grab', '--no-sound', '--skip-menu']
    command += ['--start', cell]
    env = dict(os.environ, OPENMW_DISABLE_CRASH_CATCHER='1', OPENMW_DEBUG_OPENGL='1')
    gl_messages: collections.Counter[str] = collections.Counter()
    renderer = None
    state = None
    done = False
    start = time.monotonic()
    with (
        (work / 'run.log').open('w') as log,
        subprocess.Popen(
            [str(v) for v in command],
            cwd=work,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            start_new_session=True,
        ) as process,
    ):
        timer = threading.Timer(TIMEOUT, lambda: os.killpg(process.pid, signal.SIGKILL))
        timer.start()
        assert process.stdout is not None
        for line in process.stdout:
            log.write(line)
            if 'CHECK done' in line:
                done = True
            elif match := CHECK_STATE.search(line):
                state = {'stance': match.group(1), 'camera': match.group(2)}
            elif match := GL_MESSAGE.search(line):
                gl_messages[f'{match.group(1)} [{match.group(2)}]: {match.group(3)}'] += 1
            elif match := GL_RENDERER.search(line):
                renderer = match.group(1).strip()
        timer.cancel()
    result = {
        'seconds': time.monotonic() - start,
        'renderer': renderer,
        'state': state,
        'gl_messages': dict(gl_messages),
    }
    problems = []
    if not done:
        problems.append('not done')
    if gl_messages:
        problems.append(f'{sum(gl_messages.values())} GL messages')
    screenshots = sorted(userdata.glob('screenshots/*.png'))
    if screenshots:
        shutil.copyfile(screenshots[-1], work / 'frame.png')
    else:
        problems.append('no screenshot')
    result['problems'] = problems
    return result


def write_config(config, morrowind, iniimporter, userdata):
    lines = [f'user-data="{userdata}"', f'data-local="{userdata / "data"}"']
    lines += [f'data="{morrowind / "Data Files"}"', f'data="{DATA}"', 'fallback-archive=Morrowind.bsa']
    lines += [f'content={v}' for v in CONTENT]
    base = config / 'openmw.base.cfg'
    base.write_text('\n'.join(lines) + '\n')
    command = [iniimporter, '--ini', morrowind / 'Morrowind.ini', '--cfg', base, '--output', config / 'openmw.cfg']
    subprocess.run([str(v) for v in command], check=True, stdout=subprocess.DEVNULL)


def write_settings(path, resolution, antialiasing):
    width, _, height = resolution.partition('x')
    text = f'[Video]\nresolution x = {width}\nresolution y = {height}\nantialiasing = {antialiasing}\n'
    text += '\n[General]\nscreenshot format = png\n'
    text += '\n[Navigator]\nenable = false\n'
    text += '\n[Cells]\npreload enabled = false\n'
    text += '\n[Physics]\nasync num threads = 0\n'
    path.write_text(text)


def psnr(actual, expected):
    difference = numpy.asarray(actual.convert('RGB'), dtype=float) - numpy.asarray(expected.convert('RGB'), dtype=float)
    mse = float(numpy.mean(difference**2))
    return math.inf if mse == 0 else 10 * math.log10(255**2 / mse)


def format_result(result):
    psnr_text = f'{result["psnr_from_aa0"]:.1f} dB' if 'psnr_from_aa0' in result else '-'
    state = result['state'] or {}
    status = ', '.join(result['problems']) or 'OK'
    return (
        f'{result["label"]:<8} aa{result["antialiasing"]} stance={state.get("stance")} camera={state.get("camera")} '
        f'{psnr_text:>8} {result["seconds"]:5.1f} s  {status}'
    )


if __name__ == '__main__':
    main()
