#!/usr/bin/env python3

import dataclasses
import os
import pathlib
import re
import shutil
import subprocess
import sys
import threading
import time

import click

HERE = pathlib.Path(__file__).resolve().parent
EXAMPLE_SUITE_DATA = (
    'game_template/data',
    'example_animated_creature/data',
    'the_hub/data',
    'integration_tests/data',
    'example_static_props/data',
)
QUICK_SAVE_KEY_MARKER = 'CHECK ready for the quick save key'
MAKE_FAILING_CHARACTER_TEST = 'save check: make the save of the character whose saves fail'
SCREENSHOT_MARKER = 'CHECK ready for the screenshot'
CLICK_MARKER = 'CHECK click at '
SHOWN_LINES = re.compile(
    r"CHECK |TEST_FAILED|' is serialized in |' is saved in |' is written to the file |Failed to save game"
    r'|Loading saved game'
)


@dataclasses.dataclass(frozen=True)
class SaveCheck:
    test: str
    slow_rename_ms: int = 0
    fail_rename: bool = False
    quick_save_keys: int = 0
    screenshot: bool = False


SAVE_CHECKS = {
    'menu_open': SaveCheck(test='save check: async save with the main menu open'),
    'quick_save_key': SaveCheck(test='save check: quick save key with the main menu open', quick_save_keys=3),
    'same_description': SaveCheck(test='save check: two new saves with the same description', slow_rename_ms=2000),
    'load_after_overwrite': SaveCheck(test='save check: load right after overwriting a save', slow_rename_ms=2000),
    'quit_after_save': SaveCheck(test='save check: quit right after the first save', slow_rename_ms=500),
    'failed_first_save': SaveCheck(test='save check: first save that fails to be written', fail_rename=True),
    'failed_save_hud_shown': SaveCheck(
        test='save check: failed save with the HUD shown', fail_rename=True, screenshot=True
    ),
    'failed_save_hud_hidden': SaveCheck(
        test='save check: failed save with the HUD hidden', fail_rename=True, screenshot=True
    ),
    'failed_open_hud_shown': SaveCheck(test='save check: save that fails to open its temporary file', screenshot=True),
    'failed_second_save': SaveCheck(test='save check: second save that fails to be written', screenshot=True),
    'failed_saves_together': SaveCheck(test='save check: two saves that fail to be written together', screenshot=True),
    'long_name': SaveCheck(test='save check: save with a name too long for a file'),
    'answer_no': SaveCheck(test='save check: answer No to load the last save', screenshot=True),
    'answer_no_with_failed_save': SaveCheck(
        test='save check: answer No to load the last save while a failed save waits to be shown', screenshot=True
    ),
    'delete_only_listed': SaveCheck(
        test='save check: delete the only listed save while a new save is written', slow_rename_ms=500
    ),
    'failed_saves_together_ok': SaveCheck(
        test='save check: OK in the dialog of two saves that fail to be written', screenshot=True
    ),
    'name_with_hash': SaveCheck(test='save check: save with # in its name', screenshot=True),
    'failed_name_with_hash': SaveCheck(test='save check: failed save with # in its name', screenshot=True),
    'message_with_path': SaveCheck(test='save check: message with a path of usual length', screenshot=True),
    'death_first_save_pending': SaveCheck(
        test='save check: death while the first save is written', slow_rename_ms=10000, screenshot=True
    ),
    'death_after_listed_save': SaveCheck(
        test='save check: death while a save is written after a listed one', slow_rename_ms=10000, screenshot=True
    ),
}


openmw_option = click.option(
    '--openmw',
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    default='.',
    show_default=True,
    help='OpenMW checkout: scripts/integration_tests.py and the test_lua_api suite.',
)
example_suite_option = click.option(
    '--example_suite',
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    required=True,
    help='Clone of https://gitlab.com/OpenMW/example-suite.',
)
output_option = click.option(
    '--output',
    type=click.Path(file_okay=False, path_type=pathlib.Path),
    required=True,
    help='Directory for the built files and the logs.',
)


@click.group(help='Checks of saving with menu.saveGame, the quick save key and failed writes of the save file.')
def main():
    pass


@main.command(
    help='Runs save checks with openmw binaries, headless: each check is a menu test of '
    'data/menu.lua, put in place of menu.lua in a copy of the test_lua_api suite of the OpenMW checkout. A check '
    'passes when the save behaves as a synchronous save does; the lines a check prints are shown either way. Checks '
    'that need a slow or a failing write of the save file preload slow_rename.c; '
    'quick_save_key presses F5 with xdotool; a check whose test asks for it gets a screenshot of the screen made with '
    'import (ImageMagick) and a click made with xdotool. A check with a screenshot prints SEE THE SCREENSHOT where '
    'another one prints PASSED: what it is about is in the picture. Before the checks each binary makes a save of a '
    'new game, which every check gets as the character "failing" with a non-empty directory saving.tmp, so every '
    'save of that character fails to be written.'
)
@click.option('--binary', 'binaries', multiple=True, required=True, help='LABEL=PATH of an openmw binary. Repeatable.')
@click.option(
    '--check',
    'checks',
    multiple=True,
    type=click.Choice(list(SAVE_CHECKS)),
    help='Check to run, all of them when not given. Repeatable.',
)
@openmw_option
@example_suite_option
@click.option('--resolution', default='640x480', show_default=True, help='Size of the game window and the screen.')
@output_option
def saves(binaries, checks, openmw, example_suite, resolution, output):
    openmw = openmw.resolve()
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ['gcc', '-shared', '-fPIC', '-O2', '-o', output / 'slow_rename.so', HERE / 'slow_rename.c', '-ldl'],
        check=True,
    )
    suites = output / 'suites'
    shutil.rmtree(suites, ignore_errors=True)
    for suite in ('test_lua_api', 'testing_util'):
        shutil.copytree(
            openmw / 'scripts/data/integration_tests' / suite,
            suites / suite,
            ignore=shutil.ignore_patterns('test_workdir'),
        )
    shutil.copyfile(HERE / 'data/menu.lua', suites / 'test_lua_api/menu.lua')
    shutil.copyfile(HERE / 'data/global.lua', suites / 'test_lua_api/save_checks_global.lua')
    shutil.copyfile(HERE / 'data/player.lua', suites / 'test_lua_api/save_checks_player.lua')
    with (suites / 'test_lua_api/test_lua_api.omwscripts').open('a') as scripts:
        scripts.write('GLOBAL: save_checks_global.lua\nPLAYER: save_checks_player.lua\n')
    failed = 0
    for binary in binaries:
        label, _, path = binary.partition('=')
        (output / label).mkdir(exist_ok=True)
        make_failing_character(
            label=label,
            binary=pathlib.Path(path).resolve(),
            openmw=openmw,
            example_suite=example_suite.resolve(),
            resolution=resolution,
            output=output,
        )
        for name in checks or SAVE_CHECKS:
            (output / label).mkdir(exist_ok=True)
            with (output / label / f'{name}.xvfb.log').open('w') as xvfb_log:
                result = subprocess.run(
                    make_xvfb_command(
                        resolution,
                        [
                            sys.executable,
                            __file__,
                            'run_save_check',
                            f'--label={label}',
                            f'--binary={pathlib.Path(path).resolve()}',
                            f'--check={name}',
                            f'--openmw={openmw}',
                            f'--example_suite={example_suite.resolve()}',
                            f'--resolution={resolution}',
                            f'--output={output}',
                        ],
                    ),
                    env=make_xvfb_env(),
                    stderr=xvfb_log,
                    check=False,
                )
            failed += result.returncode != 0
    print(f'Logs: {output}')
    sys.exit(f'{failed} checks failed' if failed else 0)


@main.command(name='run_save_check', hidden=True)
@click.option('--label', required=True)
@click.option('--binary', required=True, type=click.Path(exists=True, dir_okay=False, path_type=pathlib.Path))
@click.option('--check', required=True, type=click.Choice(list(SAVE_CHECKS)))
@click.option('--openmw', required=True, type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path))
@click.option('--example_suite', required=True, type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path))
@click.option('--resolution', required=True)
@click.option('--output', required=True, type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path))
def run_save_check(label, binary, check, openmw, example_suite, resolution, output):
    save_check = SAVE_CHECKS[check]
    work = output / label / check
    shutil.rmtree(work, ignore_errors=True)
    env = dict(os.environ, OPENMW_DISABLE_CRASH_CATCHER='1', PYTHONUNBUFFERED='1')
    if save_check.slow_rename_ms > 0 or save_check.fail_rename:
        env['LD_PRELOAD'] = str(output / 'slow_rename.so')
    if save_check.slow_rename_ms > 0:
        env['SLOW_RENAME_MS'] = str(save_check.slow_rename_ms)
    if save_check.fail_rename:
        env['FAIL_RENAME'] = '1'
    env['FAILING_CHARACTER'] = str(output / label / 'failing')
    env['FAILING_CHARACTER_USERDATA'] = str(work / 'test_lua_api/userdata')
    env['FAILING_CHARACTER_OPENMW'] = str(binary)
    command = make_runner_command(
        omw=HERE / 'with_failing_character.sh',
        work=work,
        openmw=openmw,
        example_suite=example_suite,
        resolution=resolution,
        suites=output / 'suites',
        test=save_check.test,
    )
    shown = []
    passed = False
    keys = None
    screenshots = 0
    with (
        (output / label / f'{check}.log').open('w') as log,
        subprocess.Popen(
            [str(v) for v in command], cwd=openmw, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True
        ) as process,
    ):
        assert process.stdout is not None
        for line in process.stdout:
            log.write(line)
            if QUICK_SAVE_KEY_MARKER in line and keys is None:
                keys = threading.Thread(target=press_quick_save_key, args=(save_check.quick_save_keys,))
                keys.start()
            elif SCREENSHOT_MARKER in line:
                screenshots += 1
                screenshot = output / label / (f'{check}.png' if screenshots == 1 else f'{check}.{screenshots}.png')
                subprocess.run(['import', '-window', 'root', screenshot], check=True)
                shown.append(f'CHECK screenshot: {screenshot}')
            elif CLICK_MARKER in line:
                x, y = line.split(CLICK_MARKER, 1)[1].split()[:2]
                click_at(x=int(x), y=int(y))
                shown.append(f'CHECK clicked at {x} {y}')
            elif 'TEST_OK' in line:
                passed = True
            elif SHOWN_LINES.search(line):
                shown.append(re.sub(r'^\[[0-9:.]+ .\] (Menu\[menu\.lua\]:\t)?', '', line.rstrip()).replace('\t', ' '))
    if keys is not None:
        keys.join()
    test_work = work / 'test_lua_api'
    if check == 'quit_after_save':
        character = read_character_setting(test_work / 'settings.cfg')
        shown.append(f'CHECK [Saves] character in settings.cfg after the quit: {character!r}')
        shown.append(f'CHECK save files after the quit: {list_saves(test_work=test_work, directories=False)}')
        passed = passed and character is not None
    if check == 'failed_first_save':
        directories = list_saves(test_work=test_work, directories=True)
        shown.append(f'CHECK character directories after the quit: {directories}')
        passed = passed and not directories
    if save_check.screenshot and passed:
        print(f'{label} {check}: SEE THE SCREENSHOT')
    else:
        print(f'{label} {check}: {"PASSED" if passed else "FAILED"}')
    for line in shown:
        print(f'    {line}')
    sys.exit(0 if passed else 1)


def make_runner_command(omw, work, openmw, example_suite, resolution, suites, test):
    command = [openmw / 'scripts/integration_tests.py', '--verbose', '--omw', omw, '--workdir', work]
    command += ['--config', example_suite, '--resolution', resolution]
    for data in EXAMPLE_SUITE_DATA:
        command += ['--data', example_suite / data]
    if test is None:
        return [*command, suites]
    return command + [suites, '--test_filter', '^' + re.sub(r'([\^$()%.\[\]*+\-?])', r'%\1', test) + '$']


# Each binary makes its own save: a binary may not load a save made by another one in a newer format
def make_failing_character(label, binary, openmw, example_suite, resolution, output):
    work = output / label / 'make_failing_character'
    shutil.rmtree(work, ignore_errors=True)
    command = make_runner_command(
        omw=binary,
        work=work,
        openmw=openmw,
        example_suite=example_suite,
        resolution=resolution,
        suites=output / 'suites',
        test=MAKE_FAILING_CHARACTER_TEST,
    )
    with (output / label / 'make_failing_character.log').open('w') as log:
        result = subprocess.run(
            [str(v) for v in make_xvfb_command(resolution, command)],
            cwd=openmw,
            env=make_xvfb_env(OPENMW_DISABLE_CRASH_CATCHER='1', PYTHONUNBUFFERED='1'),
            stdout=log,
            stderr=subprocess.STDOUT,
            check=False,
        )
    saves = sorted((work / 'test_lua_api/userdata/saves').glob('*/start.omwsave'))
    if result.returncode != 0 or len(saves) != 1:
        sys.exit(f'{label}: failed to make the save of the character "failing", see {log.name}')
    character = output / label / 'failing'
    shutil.rmtree(character, ignore_errors=True)
    (character / 'saving.tmp').mkdir(parents=True)
    (character / 'saving.tmp/keep').touch()
    shutil.copyfile(saves[0], character / 'start.omwsave')


def press_quick_save_key(count):
    time.sleep(1)
    window = subprocess.run(
        ['xdotool', 'search', '--onlyvisible', '--name', 'OpenMW'], capture_output=True, text=True, check=True
    ).stdout.split()[0]
    subprocess.run(['xdotool', 'windowfocus', window], check=True)
    subprocess.run(['xdotool', 'mousemove', '--window', window, '320', '400'], check=True)
    for _ in range(count):
        subprocess.run(['xdotool', 'key', 'F5'], check=True)
        time.sleep(1.5)


def click_at(x, y):
    window = subprocess.run(
        ['xdotool', 'search', '--onlyvisible', '--name', 'OpenMW'], capture_output=True, text=True, check=True
    ).stdout.split()[0]
    subprocess.run(['xdotool', 'windowfocus', window], check=True)
    subprocess.run(['xdotool', 'mousemove', '--window', window, str(x), str(y)], check=True)
    time.sleep(0.2)
    subprocess.run(['xdotool', 'click', '1'], check=True)


def read_character_setting(path):
    section = None
    for line in path.read_text().splitlines():
        if line.startswith('['):
            section = line.strip()
        elif section == '[Saves]' and line.startswith('character ='):
            return line.split('=', 1)[1].strip()
    return None


def list_saves(test_work, directories):
    saves_dir = test_work / 'userdata/saves'
    found = (v for v in saves_dir.glob('*' if directories else '*/*.omwsave') if v.is_dir() == directories)
    return sorted(str(v.relative_to(saves_dir)) for v in found if 'failing' not in v.parts)


def make_xvfb_command(resolution, command):
    return ['xvfb-run', '--auto-servernum', '--server-args', f'-screen 0 {resolution}x24', *command]


def make_xvfb_env(**values):
    env = {k: v for k, v in os.environ.items() if k != 'WAYLAND_DISPLAY'}
    return dict(env, SDL_VIDEODRIVER='x11', LIBGL_ALWAYS_SOFTWARE='1', **values)


if __name__ == '__main__':
    main()
