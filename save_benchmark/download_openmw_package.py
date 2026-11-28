#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["click"]
# ///

import fnmatch
import io
import json
import os
import pathlib
import tarfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile

import click


def open_url(url, headers):
    # At most about four minutes of waiting per request, so a job with a stuck call fails early.
    for attempt in range(6):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=600)
        except urllib.error.HTTPError as error:
            if error.code != 429 and error.code < 500 or attempt == 5:
                raise
            delay = min(int(error.headers.get('Retry-After') or 0) or 15 * 2**attempt, 60)
            click.echo(f'HTTP {error.code} for {url}, retrying in {delay} s')
            time.sleep(delay)
    raise AssertionError('unreachable')


# Tokens may lack the permission for an endpoint: a project access token in GITLAB_ACCESS_TOKEN may not read
# artifacts, the job token is refused for artifacts of other pipelines. Try each way in turn and stop at the first
# answer that is not a refusal.
def request(url, artifacts=False):
    private = {'PRIVATE-TOKEN': os.environ['GITLAB_ACCESS_TOKEN']} if os.environ.get('GITLAB_ACCESS_TOKEN') else None
    job = {'JOB-TOKEN': os.environ['CI_JOB_TOKEN']} if os.environ.get('CI_JOB_TOKEN') else None
    candidates = [{}, private, job] if artifacts else [private, {}]
    candidates = [headers for headers in candidates if headers is not None]
    for i, headers in enumerate(candidates):
        try:
            return open_url(url, headers)
        except urllib.error.HTTPError as error:
            if error.code not in (401, 403, 404) or i + 1 == len(candidates):
                raise
            click.echo(f'HTTP {error.code} for {url} with {", ".join(headers) or "no token"}, trying the next way')
    raise AssertionError('unreachable')


def get_json(url):
    with request(url) as response:
        return json.load(response)


def find_package_job(api, commit, job_name):
    # The pipeline may have failed in another job, the package job only has to succeed.
    pipelines = get_json(f'{api}/pipelines?sha={commit}&source=push')
    for pipeline in pipelines:
        for job in get_json(f'{api}/pipelines/{pipeline["id"]}/jobs?scope[]=success&per_page=100'):
            if job['name'] == job_name and any(v['file_type'] == 'archive' for v in job.get('artifacts', [])):
                return job
    return None


def extract_package(archive, destination, pattern):
    with zipfile.ZipFile(io.BytesIO(archive)) as artifacts:
        packages = [name for name in artifacts.namelist() if fnmatch.fnmatchcase(name, pattern)]
        if not packages:
            raise click.ClickException(f'the artifacts have no {pattern}')
        destination.mkdir(parents=True, exist_ok=True)
        for name in packages:
            data = io.BytesIO(artifacts.read(name))
            if name.endswith('.zip'):
                with zipfile.ZipFile(data) as package:
                    package.extractall(destination)
                continue
            with tarfile.open(fileobj=data, mode='r:*') as package:
                if hasattr(tarfile, 'tar_filter'):
                    package.extractall(destination, filter='tar')
                else:
                    package.extractall(destination)


@click.command(
    help='Finds the nearest first-parent ancestor of COMMIT whose push pipeline has a successful JOB with its artifacts '
    'and extracts the package into DESTINATION. Falls back to the latest package built on the default branch unless '
    '--no_fallback is given.'
)
@click.argument('destination', type=click.Path(file_okay=False, path_type=pathlib.Path))
@click.option('--commit', default=lambda: os.environ.get('CI_MERGE_REQUEST_DIFF_BASE_SHA'), required=True)
@click.option(
    '--project', default='OpenMW/openmw', show_default=True, help='Project whose pipelines built the package.'
)
@click.option('--job', 'job_name', default='Almalinux_Generic', show_default=True)
@click.option(
    '--package',
    'package_pattern',
    default='build/OpenMW*.tar.xz',
    show_default=True,
    help='Glob of the package files in the artifacts, .tar.* or .zip, extracted into DESTINATION.',
)
@click.option('--api_url', default=lambda: os.environ.get('CI_API_V4_URL', 'https://gitlab.com/api/v4'))
@click.option('--max_commits', default=50, show_default=True)
@click.option('--no_fallback', is_flag=True, help='Fail when no package is found instead of taking the latest one.')
@click.option('--dry_run', is_flag=True, help='Print the job instead of downloading its artifacts.')
def main(destination, commit, project, job_name, package_pattern, api_url, max_commits, no_fallback, dry_run):
    api = f'{api_url}/projects/{urllib.parse.quote(project, safe="")}'
    requested = commit
    # Pipelines are found by the full hash only.
    commit = get_json(f'{api}/repository/commits/{commit}')['id']
    job = None
    for _ in range(max_commits):
        job = find_package_job(api=api, commit=commit, job_name=job_name)
        if job is not None:
            break
        parents = get_json(f'{api}/repository/commits/{commit}')['parent_ids']
        if not parents:
            break
        commit = parents[0]
    if job is not None:
        click.echo(f'package: {commit}, job {job["web_url"]}')
        url = f'{api}/jobs/{job["id"]}/artifacts'
    elif no_fallback:
        raise click.ClickException(f'no package of {job_name} found for {requested} in {project}')
    else:
        click.echo(f'baseline: no package found, falling back to the latest one of {job_name} on the default branch')
        branch = get_json(api)['default_branch']
        url = f'{api}/jobs/artifacts/{branch}/download?job={job_name}'
    if dry_run:
        click.echo(url)
        return
    with request(url, artifacts=True) as response:
        extract_package(archive=response.read(), destination=destination, pattern=package_pattern)


if __name__ == '__main__':
    main()
