#!/usr/bin/env python3
"""Package the sole FPM release executable and check the packaged copy."""

import argparse
import hashlib
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tarfile
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[1]


def check(executable, *args, **kwargs):
    result = subprocess.run(
        [str(executable), *args], check=True, capture_output=True,
        text=True, timeout=60, **kwargs,
    )
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', required=True, choices=(
        'windows-x86_64', 'linux-x86_64', 'macos-arm64',
    ))
    args = parser.parse_args()
    expected = {
        'windows-x86_64': ('Windows', {'amd64', 'x86_64'}),
        'linux-x86_64': ('Linux', {'x86_64', 'amd64'}),
        'macos-arm64': ('Darwin', {'arm64', 'aarch64'}),
    }
    system, machines = expected[args.platform]
    if platform.system() != system or platform.machine().lower() not in machines:
        raise RuntimeError(f'Runner does not match {args.platform}')

    suffix = '.exe' if system == 'Windows' else ''
    # A clean Actions checkout has just one build profile/compiler combination.
    candidates = list((ROOT / 'build').glob(
        f'*/app/fortfront-interpreter{suffix}'
    ))
    if len(candidates) != 1:
        raise RuntimeError(f'Expected one FPM executable, found: {candidates}')

    name = f'ffort-{args.platform}'
    output = ROOT / 'build' / 'downloads'
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as staging:
        package = Path(staging) / name
        package.mkdir()
        executable = package / f'ffort{suffix}'
        shutil.copy2(candidates[0], executable)
        for source, destination in (
            ('LICENSE', 'LICENSE'),
            ('THIRD_PARTY_NOTICES.md', 'THIRD_PARTY_NOTICES.md'),
            ('vendor/fortfront/LICENSE', 'FORTFRONT-LICENSE'),
            ('docs/BINARY-DOWNLOADS.md', 'BINARY-DOWNLOADS.md'),
        ):
            shutil.copy2(ROOT / source, package / destination)
        (package / 'BUILD.txt').write_text(
            f"Commit: {os.environ.get('GITHUB_SHA', 'local')}\n"
            f'Platform: {args.platform}\n'
            f"Workflow: {os.environ.get('GITHUB_RUN_ID', 'local')}\n",
            encoding='utf-8',
        )
        # Run outside the source tree to exercise the copied executable.
        check(executable, '--version', cwd=package)
        check(executable, '--help', cwd=package)
        check(executable, '--check', str(ROOT / 'examples/sum_squares.f90'), cwd=package)
        batch = check(executable, str(ROOT / 'examples/sum_squares.f90'), cwd=package)
        if '385' not in batch or '11' not in batch:
            raise RuntimeError(f'Unexpected sum_squares output: {batch!r}')
        repl = check(
            executable, '--repl', '--nologo', '--prompt', '',
            input='integer :: n\nn = 5\nn*n\n.quit!\n', cwd=package,
        )
        if repl.strip() != '25':
            raise RuntimeError(f'Unexpected REPL output: {repl!r}')

        if system == 'Windows':
            archive = output / f'{name}.zip'
            with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as bundle:
                for item in sorted(package.iterdir()):
                    bundle.write(item, f'{name}/{item.name}')
        else:
            archive = output / f'{name}.tar.gz'
            with tarfile.open(archive, 'w:gz') as bundle:
                bundle.add(package, arcname=name)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    archive.with_name(archive.name + '.sha256').write_text(
        f'{digest}  {archive.name}\n', encoding='utf-8',
    )
    print(f'Packaged and smoke-tested {archive.name}')


if __name__ == '__main__':
    main()
