#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["click"]
# ///

import json
import urllib.error
import urllib.parse
import urllib.request

import click


def get_json(url):
    with urllib.request.urlopen(url, timeout=120) as response:
        return json.load(response)


@click.command(help='Prints a metric of the save benchmark reports of the latest pipelines on a branch.')
@click.option('--project', default='OpenMW/openmw', show_default=True)
@click.option('--branch', default='master', show_default=True)
@click.option('--job', 'job_name', default='Almalinux_Save_Benchmark', show_default=True)
@click.option('--pipelines', default=20, show_default=True, help='Number of the latest push pipelines to look at.')
@click.option('--metric', default='cells_ms', show_default=True)
@click.option('--api_url', default='https://gitlab.com/api/v4', show_default=True)
def main(project, branch, job_name, pipelines, metric, api_url):
    api = f'{api_url}/projects/{urllib.parse.quote(project, safe="")}'
    rows = []
    sizes = []
    for pipeline in get_json(f'{api}/pipelines?ref={branch}&source=push&per_page={pipelines}'):
        jobs = get_json(f'{api}/pipelines/{pipeline["id"]}/jobs?scope[]=success&per_page=100')
        job = next((job for job in jobs if job['name'] == job_name), None)
        if job is None:
            continue
        try:
            report = get_json(f'{api}/jobs/{job["id"]}/artifacts/save_benchmark_output/report.json')
        except urllib.error.HTTPError:
            continue
        label = report['labels'][0]
        values = {}
        for size, per_label in report['results'].items():
            value = per_label.get(label, {}).get(metric)
            if value is not None:
                values[size] = value['median']
                if size not in sizes:
                    sizes.append(size)
        rows.append((pipeline['created_at'][:16], pipeline['sha'][:10], values))
    click.echo(f'{"pipeline created":16} {"commit":10}' + ''.join(f' {size:>10}' for size in sizes))
    for created, sha, values in reversed(rows):
        cells = ''.join(f' {values[size]:10.2f}' if size in values else f' {"-":>10}' for size in sizes)
        click.echo(f'{created:16} {sha:10}{cells}')


if __name__ == '__main__':
    main()
