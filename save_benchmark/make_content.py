#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["click"]
# ///

import pathlib
import struct

import click

WORDS = (
    'ash storm netch guar shrine ancestor tomb ruin velothi dwemer scroll pilgrim ebony glass bonemold ordinator '
    'temple council house fortress mages fighters thieves tribunal sermon ashlander kwama mine egg scrib silt strider '
    'cliff racer'
).split()

# Records copied from example-suite under new ids: (type, source file relative to the example-suite, id, copies).
CLONES = (
    ('NPC_', 'game_template/data/template.omwgame', 'Player', 'save_benchmark_npc', 16),
    ('CREA', 'example_animated_creature/data/landracer.omwaddon', 'LandRacer', 'save_benchmark_creature', 16),
    ('CREA', 'example_animated_creature/data/landracer.omwaddon', 'LandRacer', 'save_benchmark_victim', 150),
    ('CONT', 'the_hub/data/the_hub.omwaddon', 'Hub_Chest01', 'save_benchmark_container', 16),
    ('ACTI', 'the_hub/data/the_hub.omwaddon', 'HubTemple_StatueLabel', 'save_benchmark_activator', 8),
    ('DOOR', 'the_hub/data/the_hub.omwaddon', 'HubEnv_DoorMuseum01', 'save_benchmark_door', 8),
    ('LIGH', 'the_hub/data/the_hub.omwaddon', 'HubEnv_BasicLight', 'save_benchmark_light', 8),
)
RESTORE_HEALTH = 75


def subrecord(name, data):
    return name.encode('ascii') + struct.pack('<I', len(data)) + data


def record(name, *subrecords, flags=0):
    body = b''.join(subrecords)
    return name.encode('ascii') + struct.pack('<III', len(body), 0, flags) + body


def zstring(value):
    return value.encode('ascii') + b'\0'


def read_chunks(data, header_size):
    position = 0
    while position + 8 <= len(data):
        name = data[position : position + 4].decode('latin-1')
        (size,) = struct.unpack_from('<I', data, position + 4)
        yield name, data[position : position + header_size + size]
        position += header_size + size


def clone_records(example_suite, record_type, source, record_id, prefix, copies):
    data = (example_suite / source).read_bytes()
    for name, chunk in read_chunks(data, 16):
        if name != record_type:
            continue
        subrecords = list(read_chunks(chunk[16:], 8))
        if not subrecords or subrecords[0][1][8:].rstrip(b'\0').decode('latin-1').lower() != record_id.lower():
            continue
        (flags,) = struct.unpack_from('<I', chunk, 12)
        result = []
        for i in range(1, copies + 1):
            new_id = f'{prefix}_{i:03d}'
            body = []
            for sub_name, sub_chunk in subrecords:
                if sub_name == 'NAME':
                    body.append(subrecord('NAME', zstring(new_id)))
                elif sub_name == 'NPCS':
                    # The player's spell list refers to a spell example-suite does not have.
                    continue
                elif sub_name == 'FNAM' and record_type in ('NPC_', 'CREA', 'CONT'):
                    body.append(subrecord('FNAM', zstring(new_id.replace('_', ' ').title())))
                else:
                    body.append(sub_chunk)
            result.append(record(record_type, *body, flags=flags))
        return result
    raise click.ClickException(f'{record_type} {record_id} not found in {source}')


def item(record_type, record_id, name, data_name, data, *extra):
    return record(
        record_type,
        subrecord('NAME', zstring(record_id)),
        subrecord('FNAM', zstring(name)),
        subrecord(data_name, data),
        *extra,
    )


def make_items():
    result = []
    for i in range(1, 9):
        text = subrecord('TEXT', ('Lorem ipsum dolor sit amet. ' * (10 * i)).encode('ascii'))
        result.append(
            item(
                'BOOK',
                f'save_benchmark_book_{i:03d}',
                f'Book {i}',
                'BKDT',
                struct.pack('<fiiii', 1, 10 * i, i % 2, -1, 0),
                text,
            )
        )
        result.append(
            item('MISC', f'save_benchmark_misc_{i:03d}', f'Misc {i}', 'MCDT', struct.pack('<fii', 0.5 * i, i, 0))
        )
    for i in range(1, 5):
        effects = struct.pack('<fi4i4i4i', 0.1, i, RESTORE_HEALTH, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1)
        result.append(item('INGR', f'save_benchmark_ingredient_{i:03d}', f'Ingredient {i}', 'IRDT', effects))
        effect = subrecord('ENAM', struct.pack('<hbbiiiii', RESTORE_HEALTH, -1, -1, 0, 0, 5, 10 * i, 10 * i))
        result.append(
            item(
                'ALCH',
                f'save_benchmark_potion_{i:03d}',
                f'Potion {i}',
                'ALDT',
                struct.pack('<fii', 0.5, 20 * i, 0),
                effect,
            )
        )
        result.append(
            item(
                'CLOT',
                f'save_benchmark_clothing_{i:03d}',
                f'Clothing {i}',
                'CTDT',
                struct.pack('<ifHH', i - 1, 1, 5 * i, 50),
            )
        )
    result.append(item('PROB', 'save_benchmark_probe_001', 'Probe', 'PBDT', struct.pack('<fifi', 1, 10, 1, 25)))
    result.append(item('LOCK', 'save_benchmark_lockpick_001', 'Lockpick', 'LKDT', struct.pack('<fifi', 1, 10, 1, 25)))
    result.append(item('REPA', 'save_benchmark_repair_001', 'Hammer', 'RIDT', struct.pack('<fiif', 2, 15, 20, 1)))
    for i in range(1, 3):
        result.append(
            item(
                'APPA',
                f'save_benchmark_apparatus_{i:03d}',
                f'Apparatus {i}',
                'AADT',
                struct.pack('<iffi', i - 1, 1, 2, 30),
            )
        )
    for i in range(1, 9):
        entries = [('LandRacer', 1), (f'save_benchmark_creature_{i:03d}', i)]
        body = [
            subrecord('NAME', zstring(f'save_benchmark_levelled_{i:03d}')),
            subrecord('DATA', struct.pack('<I', 1)),
            subrecord('NNAM', bytes([10 * (i % 3)])),
            subrecord('INDX', struct.pack('<I', len(entries))),
        ]
        for creature, level in entries:
            body += [subrecord('CNAM', zstring(creature)), subrecord('INTV', struct.pack('<H', level))]
        result.append(record('LEVC', *body))
    return result


def make_text(seed, length):
    words = []
    state = seed * 2654435761 % 4294967296
    while sum(len(word) + 1 for word in words) < length:
        state = (state * 1103515245 + 12345) % 2147483648
        words.append(WORDS[state % len(WORDS)])
    text = ' '.join(words)
    return text[0].upper() + text[1:] + '.'


def make_info(info_id, previous_id, next_id, dialogue_type, index, response, *extra):
    return record(
        'INFO',
        subrecord('INAM', zstring(info_id)),
        subrecord('PNAM', zstring(previous_id)),
        subrecord('NNAM', zstring(next_id)),
        subrecord('DATA', struct.pack('<iibbbx', dialogue_type, index, -1, -1, -1)),
        subrecord('NAME', response.encode('ascii')),
        *extra,
    )


def make_quest(quest, stages, entry_length):
    journal = 4
    result = [
        record('DIAL', subrecord('NAME', zstring(f'save_benchmark_quest_{quest}')), subrecord('DATA', bytes([journal])))
    ]
    ids = [f'sbq{quest}_{stage}' for stage in range(stages + 1)]
    for stage, info_id in enumerate(ids):
        previous_id = ids[stage - 1] if stage > 0 else ''
        next_id = ids[stage + 1] if stage + 1 < len(ids) else ''
        if stage == 0:
            result.append(
                make_info(
                    info_id, previous_id, next_id, journal, 0, f'Save benchmark quest {quest}', subrecord('QSTN', b'\1')
                )
            )
        else:
            extra = (subrecord('QSTF', b'\1'),) if stage == stages else ()
            text = make_text(seed=quest * 1000 + stage, length=entry_length)
            result.append(make_info(info_id, previous_id, next_id, journal, stage * 10, text, *extra))
    return result


@click.command(
    help='Writes the content file of the save benchmark: object records with string ids, journal quests, topics, '
    'globals and two exterior cells that give the global map its size. The defaults follow the median of large saves.'
)
@click.argument('output', type=click.Path(dir_okay=False, path_type=pathlib.Path))
@click.option(
    '--example_suite',
    required=True,
    type=click.Path(exists=True, file_okay=False, path_type=pathlib.Path),
    help='Example-suite checkout to copy records from.',
)
@click.option('--quests', default=800, show_default=True, help='Journal quests, enough for the largest save.')
@click.option('--stages', default=7, show_default=True, help='Journal entries per quest.')
@click.option('--entry_length', default=250, show_default=True, help='Characters per journal entry.')
@click.option('--topics', default=250, show_default=True)
@click.option('--globals', 'global_count', default=150, show_default=True)
@click.option(
    '--map_bounds', default='-139,49,-59,34', show_default=True, help='Exterior cells min_x,max_x,min_y,max_y.'
)
def main(output, example_suite, quests, stages, entry_length, topics, global_count, map_bounds):
    records = []
    min_x, max_x, min_y, max_y = (int(v) for v in map_bounds.split(','))
    for x, y in ((min_x, min_y), (max_x, max_y)):
        records.append(record('CELL', subrecord('NAME', b'\0'), subrecord('DATA', struct.pack('<Iii', 0, x, y))))
    for record_type, source, record_id, prefix, copies in CLONES:
        records.extend(
            clone_records(
                example_suite=example_suite,
                record_type=record_type,
                source=source,
                record_id=record_id,
                prefix=prefix,
                copies=copies,
            )
        )
    records.extend(make_items())
    for i in range(global_count):
        records.append(
            record(
                'GLOB',
                subrecord('NAME', zstring(f'save_benchmark_global_{i}')),
                subrecord('FNAM', b's'),
                subrecord('FLTV', struct.pack('<f', i)),
            )
        )
    for quest in range(quests):
        records.extend(make_quest(quest=quest, stages=stages, entry_length=entry_length))
    topic = 0
    for i in range(topics):
        records.append(
            record('DIAL', subrecord('NAME', zstring(f'save benchmark topic {i}')), subrecord('DATA', bytes([topic])))
        )
        records.append(make_info(f'sbt{i}', '', '', topic, 0, make_text(seed=1000000 + i, length=120)))
    header = struct.pack('<fI', 1.3, 0) + b'save benchmark'.ljust(32, b'\0') + b'generated'.ljust(256, b'\0')
    header += struct.pack('<I', len(records))
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(record('TES3', subrecord('HEDR', header)) + b''.join(records))
    click.echo(f'{output}: {len(records)} records, {output.stat().st_size} bytes')


if __name__ == '__main__':
    main()
