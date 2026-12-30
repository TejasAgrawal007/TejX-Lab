"""Print the BUILD_SETTINGS lines of test.sh for a checkout at another pin: python3 build-settings.py TREE"""
import re
import sys
from pathlib import Path

source = (Path(__file__).parent / "test.sh").read_text()
function = re.search(r"^def build_settings\(path\):\n(?:    .*\n|\n)+", source, re.M).group(0)
scope = {}
exec("from pathlib import Path\nimport hashlib, re\nimport xml.etree.ElementTree as ET\n" + function, scope)
for name in re.findall(r'^    "([^"]+)": "[0-9a-f]{16}",$', source, re.M):
    print(f'    "{name}": "{scope["build_settings"](str(Path(sys.argv[1]) / name))}",')
