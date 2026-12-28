"""Keep the public app version consistent without changing builds or backup formats."""
import plistlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
version = (ROOT / 'VERSION').read_text().strip()
if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version):
    raise SystemExit('VERSION must contain a three-part release number.')

errors = []
project = (ROOT / 'SubLedger.xcodeproj/project.pbxproj').read_text()
versions = re.findall(r'\bMARKETING_VERSION\s*=\s*([^;]+);', project)
if versions != [version] * 4:
    errors.append(f'Expected {version} for both targets in Debug and Release, found {versions}.')

for target in ('SubLedger', 'OrbitWidget'):
    info = plistlib.loads((ROOT / target / 'Info.plist').read_bytes())
    if info.get('CFBundleShortVersionString') != '$(MARKETING_VERSION)':
        errors.append(f'{target} must use MARKETING_VERSION for its public version.')

for path in ('README.md', 'Docs/AppStore.md', 'Docs/Guide.md', 'Docs/Roadmap.md',
             'Docs/privacy.html', 'Docs/support.html'):
    content = (ROOT / path).read_text()
    labels = re.findall(
        r'(?:Orbidue |Version (?:\| )?|Highlights of |public version stays at )'
        r'(?:\*\*)?([0-9]+(?:\.[0-9]+)+)', content
    )
    if set(labels) != {version}:
        errors.append(f'{path} must describe Orbidue {version}, found {labels}.')

if errors:
    raise SystemExit('\n'.join(errors))
print(f'Orbidue {version} verified for the app, widget and documentation.')
