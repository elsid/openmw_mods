#!/usr/bin/env python3

import collections
import io
import itertools
import json
import math
import os
import pathlib
import re
import shutil
import signal
import struct
import subprocess
import threading
import time

import click
import numpy
from PIL import Image

DATA = pathlib.Path(__file__).resolve().parent / 'data'
CELL = 'Museum of Wonders'
EXAMPLE_SUITE_DATA = ('game_template/data', 'the_hub/data')
CONTENT = ('template.omwgame', 'the_hub.omwaddon', 'save_thumbnail_check.omwscripts')
THUMBNAIL_WIDTH = 518
THUMBNAIL_HEIGHT = 266
MIN_PSNR = 42
TIMEOUT = 120
GL_MESSAGE = re.compile(r'OpenGL (.+?) \[(.+?)\]: (.*)')
GL_RENDERER = re.compile(r'OpenGL Renderer: (.*)')
DEFAULT_RESOLUTIONS = (
    '1920x1080',
    '1366x768',
    '1281x721',
    '3440x1440',
    '1080x1920',
    '801x601',
    '400x300',
)
POST_PROCESSING_CHAIN = 'bloomlinear,adjustments'


@click.group(help='Checks the thumbnail of a save against the frame it is scaled from.')
def main():
    pass


@main.command(
    help='Starts openmw once per binary and configuration (window size, antialiasing, post-processing) in the museum '
    'of the_hub, pauses the world with the HUD hidden, takes a screenshot and saves. A run is OK when the screenshot '
    f'has the requested size, OPENMW_DEBUG_OPENGL=1 logs no message and the thumbnail is at least {MIN_PSNR} dB PSNR '
    'from the screenshot cropped as the engine crops it and scaled either with a box filter (bilinear when scaling up) '
    'or as a linear glBlitFramebuffer samples it, whichever is closer. '
    'openmw runs in the display of this process.'
)
@click.option('--binary', 'binaries', multiple=True, required=True, help='LABEL=PATH of an openmw binary. Repeatable.')
@click.option(
    '--resolution',
    'resolutions',
    multiple=True,
    default=DEFAULT_RESOLUTIONS,
    show_default=True,
    help='Size of the game window. Repeatable.',
)
@click.option(
    '--antialiasing',
    'antialiasings',
    multiple=True,
    type=int,
    default=(0, 4),
    show_default=True,
    help='Value of [Video] antialiasing. Repeatable.',
)
@click.option(
    '--post_processing',
    'post_processings',
    multiple=True,
    type=click.Choice(['off', 'on']),
    default=('off',),
    show_default=True,
    help=f'off, or on with the chain {POST_PROCESSING_CHAIN}. Repeatable.',
)
@click.option(
    '--example_suite',
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    required=True,
    help='Clone of https://gitlab.com/OpenMW/example-suite.',
)
@click.option(
    '--setting',
    'settings',
    multiple=True,
    help='CATEGORY:NAME=VALUE added to the settings.cfg of every run, e.g. "Video:window border=false". Repeatable.',
)
@click.option('--output', type=click.Path(file_okay=False, path_type=pathlib.Path), required=True)
def run(binaries, resolutions, antialiasings, post_processings, example_suite, settings, output):
    output = output.resolve()
    results = []
    for resolution, antialiasing, post_processing, binary in itertools.product(
        resolutions, antialiasings, post_processings, binaries
    ):
        label, _, path = binary.partition('=')
        work = output / f'{resolution}_aa{antialiasing}_pp{post_processing}' / label
        shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True)
        result = run_one(
            binary=pathlib.Path(path).resolve(),
            example_suite=example_suite.resolve(),
            resolution=resolution,
            antialiasing=antialiasing,
            post_processing=post_processing == 'on',
            settings=settings,
            work=work,
        )
        result.update(
            label=label,
            resolution=resolution,
            antialiasing=antialiasing,
            post_processing=post_processing,
            work=str(work),
        )
        (work / 'result.json').write_text(json.dumps(result, indent=1))
        results.append(result)
        print(format_result(result), flush=True)
    (output / 'results.json').write_text(json.dumps(results, indent=1))
    print_summary(results=results, labels=[v.partition('=')[0] for v in binaries])


def run_one(binary, example_suite, resolution, antialiasing, post_processing, settings, work):
    config = work / 'config'
    config.mkdir()
    userdata = work / 'userdata'
    write_config(path=config / 'openmw.cfg', example_suite=example_suite, userdata=userdata)
    write_settings(
        path=config / 'settings.cfg',
        example_suite=example_suite,
        resolution=resolution,
        antialiasing=antialiasing,
        post_processing=post_processing,
        settings=settings,
    )
    command = [binary, '--replace=config', '--config', config, '--no-grab', '--no-sound', '--skip-menu']
    command += ['--start', CELL]
    env = dict(os.environ, OPENMW_DISABLE_CRASH_CATCHER='1', OPENMW_DEBUG_OPENGL='1')
    gl_messages: collections.Counter[str] = collections.Counter()
    renderer = None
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
            elif match := GL_MESSAGE.search(line):
                gl_messages[f'{match.group(1)} [{match.group(2)}]: {match.group(3)}'] += 1
            elif match := GL_RENDERER.search(line):
                renderer = match.group(1).strip()
        timer.cancel()
    result = {'seconds': time.monotonic() - start, 'renderer': renderer, 'gl_messages': dict(gl_messages)}
    problems = []
    if not done:
        problems.append('not done')
    if gl_messages:
        problems.append(f'{sum(gl_messages.values())} GL messages')
    screenshots = sorted(userdata.glob('screenshots/*.png'))
    saves = sorted(userdata.glob('saves/*/thumbnail*.omwsave'))
    if not screenshots:
        problems.append('no screenshot')
    if not saves:
        problems.append('no save')
    if screenshots and saves:
        frame = Image.open(screenshots[-1]).convert('RGB')
        thumbnail = read_thumbnail(saves[-1])
        thumbnail.save(work / 'thumbnail.png')
        reference = make_reference(frame)
        reference.save(work / 'reference.png')
        blit_reference = make_blit_reference(frame)
        blit_reference.save(work / 'reference_blit.png')
        result['frame_size'] = '{}x{}'.format(*frame.size)
        if result['frame_size'] != resolution:
            problems.append(f'frame {result["frame_size"]}')
        if thumbnail.size == reference.size:
            result['psnr'] = max(psnr(thumbnail, reference), psnr(thumbnail, blit_reference))
            if result['psnr'] < MIN_PSNR:
                problems.append(f'PSNR {result["psnr"]:.1f} dB')
        else:
            problems.append('thumbnail {}x{}'.format(*thumbnail.size))
    result['problems'] = problems
    return result


def write_config(path, example_suite, userdata):
    lines = [f'user-data="{userdata}"', f'data-local="{userdata / "data"}"']
    lines += [f'data="{example_suite / v}"' for v in EXAMPLE_SUITE_DATA]
    lines += [f'data="{DATA}"']
    lines += [f'content={v}' for v in CONTENT]
    path.write_text('\n'.join(lines) + '\n')


def write_settings(path, example_suite, resolution, antialiasing, post_processing, settings):
    width, _, height = resolution.partition('x')
    text = (example_suite / 'settings.cfg').read_text()
    text += f'\n[Video]\nresolution x = {width}\nresolution y = {height}\nantialiasing = {antialiasing}\n'
    text += '\n[General]\nscreenshot format = png\n'
    text += '\n[Navigator]\nenable = false\n'
    text += '\n[Cells]\npreload enabled = false\n'
    text += '\n[Physics]\nasync num threads = 0\n'
    if post_processing:
        text += f'\n[Post Processing]\nenabled = true\nchain = {POST_PROCESSING_CHAIN}\n'
    for value in settings:
        category, colon, rest = value.partition(':')
        name, equals, setting = rest.partition('=')
        if not colon or not equals:
            raise click.BadParameter(f'expected CATEGORY:NAME=VALUE, got {value!r}', param_hint='--setting')
        text += f'\n[{category.strip()}]\n{name.strip()} = {setting.strip()}\n'
    path.write_text(text)


def read_thumbnail(save):
    data = save.read_bytes()
    index = data.index(b'SCRN')
    (size,) = struct.unpack_from('<I', data, index + 4)
    return Image.open(io.BytesIO(data[index + 8 : index + 8 + size])).convert('RGB')


# Crop as ReadImageFromFramebufferCallback in apps/openmw/mwrender/screenshotmanager.cpp
def crop(frame):
    width, height = frame.size
    aspect = THUMBNAIL_WIDTH / THUMBNAIL_HEIGHT
    left = max(0, int(width - height * aspect) // 2)
    top = max(0, int(height - width / aspect) // 2)
    return frame.crop((left, top, width - left, height - top))


def make_reference(frame):
    cropped = crop(frame)
    upscaled = cropped.width < THUMBNAIL_WIDTH or cropped.height < THUMBNAIL_HEIGHT
    method = Image.Resampling.BILINEAR if upscaled else Image.Resampling.BOX
    return cropped.resize((THUMBNAIL_WIDTH, THUMBNAIL_HEIGHT), method)


# A linear glBlitFramebuffer interpolates the 2x2 source pixels around the centre of every destination pixel and skips
# the others.
def make_blit_reference(frame):
    source = numpy.asarray(crop(frame), dtype=numpy.float64)
    height, width = source.shape[:2]
    xs = (numpy.arange(THUMBNAIL_WIDTH) + 0.5) * width / THUMBNAIL_WIDTH - 0.5
    ys = (numpy.arange(THUMBNAIL_HEIGHT) + 0.5) * height / THUMBNAIL_HEIGHT - 0.5
    x0 = numpy.clip(numpy.floor(xs).astype(int), 0, width - 1)
    y0 = numpy.clip(numpy.floor(ys).astype(int), 0, height - 1)
    x1 = numpy.minimum(x0 + 1, width - 1)
    y1 = numpy.minimum(y0 + 1, height - 1)
    fx = numpy.clip(xs - numpy.floor(xs), 0, 1)[None, :, None]
    fy = numpy.clip(ys - numpy.floor(ys), 0, 1)[:, None, None]
    top = source[y0][:, x0] * (1 - fx) + source[y0][:, x1] * fx
    bottom = source[y1][:, x0] * (1 - fx) + source[y1][:, x1] * fx
    return Image.fromarray(numpy.clip(numpy.rint(top * (1 - fy) + bottom * fy), 0, 255).astype(numpy.uint8))


def psnr(actual, expected):
    mse = numpy.mean((numpy.asarray(actual, dtype=numpy.float64) - numpy.asarray(expected, dtype=numpy.float64)) ** 2)
    return 10 * math.log10(255**2 / mse) if mse > 0 else math.inf


def format_result(result):
    head = f'{result["resolution"]:>9} aa{result["antialiasing"]} pp{result["post_processing"]:<3} {result["label"]:<8}'
    psnr_text = f'{result["psnr"]:.1f} dB' if 'psnr' in result else '-'
    status = ', '.join(result['problems']) or 'OK'
    return f'{head} {psnr_text:>8} {result["seconds"]:5.1f} s  {status}'


def print_summary(results, labels):
    renderers = sorted({v['renderer'] for v in results if v.get('renderer')})
    print(f'renderers: {renderers}')
    print()
    print('| window | antialiasing | post-processing | ' + ' | '.join(f'{v} PSNR, dB' for v in labels) + ' |')
    print('|---|---|---|' + '---|' * len(labels))
    by_config = collections.defaultdict(dict)
    for result in results:
        by_config[(result['resolution'], result['antialiasing'], result['post_processing'])][result['label']] = result
    for (resolution, antialiasing, post_processing), by_label in by_config.items():
        cells = []
        for label in labels:
            result = by_label.get(label)
            if result is None:
                cells.append('')
                continue
            text = f'{result["psnr"]:.1f}' if 'psnr' in result else '-'
            cells.append(f'{text} ({", ".join(result["problems"])})' if result['problems'] else text)
        print(f'| {resolution} | {antialiasing} | {post_processing} | ' + ' | '.join(cells) + ' |')
    messages: collections.Counter[str] = collections.Counter()
    for result in results:
        messages.update(result['gl_messages'])
    for message, count in messages.most_common(20):
        print(f'{count:6} {message}')


if __name__ == '__main__':
    main()
