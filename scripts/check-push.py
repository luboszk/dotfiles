"""Check outgoing Git objects, not the working tree. Never display matched values."""
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def git(*args):
    return subprocess.check_output(['git', *args])


private = re.compile(r'(^|/)(dot-pi/|dot-config/himalaya/|dot-config/opencode/service\.json$|\.claude/settings\.local\.json$|(?:dot-|\.)(?:env|secrets)(?:\.|$)|auth\.json$|.*\.local$|(?:dot-|\.)gitconfig-(?:personal|work)$)')
patterns = {
    'personal email': rb'[\w.+-]+@(?!users\.noreply\.github\.com\b)[\w.-]+\.[a-z]{2,}\b',
    'device identifier': rb'\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b|["\']device[_-]?id["\']\s*:',
    'literal credential': rb'''(?im)^\s*(?:export\s+)?["']?[\w.-]*(?:password|passwd|secret|api[_-]?key|token)["']?\s*[:=]\s*["']?[a-z0-9_./+-]{4,}''',
}


def inspect(data, label):
    data = data.replace(b'git@github.com:', b'')
    for kind, pattern in patterns.items():
        if re.search(pattern, data, re.I):
            sys.exit(f'Push blocked: {kind} in {label}. Remove it from outgoing history.')


def outgoing():
    commits = set()
    for line in sys.stdin:
        _, new, _, old = line.split()
        if not int(new, 16):  # deletion
            continue
        if git('cat-file', '-t', new).strip() == b'tag':
            inspect(git('cat-file', 'tag', new), 'tag metadata')
        tip = git('rev-parse', '--verify', new + '^{commit}').strip().decode()
        exclude = ['^' + old] if int(old, 16) else ['--not', '--remotes=' + sys.argv[1]]
        commits.update(git('rev-list', tip, *exclude).decode().splitlines())
    return commits


def scan(folder, commits):
    labels = {}
    for commit in sorted(commits):
        short = commit[:10]
        message = git('show', '-s', '--format=%ae%n%ce%n%B', commit)
        inspect(message, short + ' metadata')
        labels[commit] = short + ' metadata'
        (folder / commit).write_bytes(message)
        for entry in git('ls-tree', '-rz', commit).split(b'\0'):
            if not entry:
                continue
            meta, name = entry.split(b'\t', 1)
            _, kind, oid = meta.decode().split()
            path = name.decode(errors='replace')
            if private.search(path) and path != 'dot-pi/agent/models.json':
                sys.exit(f'Push blocked: private file in {short}. Untrack it and fix outgoing history.')
            inspect(name, short + ' filename')
            if oid in labels or kind != 'blob':
                continue
            data = git('cat-file', 'blob', oid)
            labels[oid] = f'{short}:{path}'
            inspect(data, labels[oid])
            (folder / oid).write_bytes(data)
    result = subprocess.run(['trivy', 'fs', '--quiet', '--scanners', 'secret', '--offline-scan',
                             '--disable-telemetry', '--skip-version-check', '--ignorefile', '/dev/null',
                             '--format', 'json', str(folder)], stdout=subprocess.PIPE, check=True)
    for item in json.loads(result.stdout).get('Results') or []:
        if item.get('Secrets'):
            location = labels.get(Path(item['Target']).name, 'outgoing history')
            sys.exit(f'Push blocked: possible secret in {location}. Remove it from outgoing history.')


if __name__ == '__main__':
    commits = outgoing()
    if commits:
        with tempfile.TemporaryDirectory() as directory:
            scan(Path(directory), commits)
    print(f'dotfiles: checked {len(commits)} outgoing commits')
