# SPDX-License-Identifier: MIT
"""TC-PAGE-011. Verify public file inventory and provenance."""
from pathlib import Path
import json
from importlib.util import spec_from_file_location, module_from_spec
spec=spec_from_file_location('publisher','scripts/site.py')
publisher=module_from_spec(spec)
spec.loader.exec_module(publisher)
target=Path('build/pages')
public=publisher.package(target)
assert sorted(public)==sorted(str(p.relative_to(target)) for p in target.rglob('*') if p.is_file())
assert json.loads((target/'manifest.json').read_bytes())['synthetic'] is True
