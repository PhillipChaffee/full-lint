"""Enforce the adapter floor on JaCoCo's aggregate production class report."""

import sys
import xml.etree.ElementTree as ET
from pathlib import Path

report = ET.parse(Path(sys.argv[1])).getroot()
if report.tag != "report" or not report.findall("package/class"):
    raise SystemExit("Missing production classes in JaCoCo report")
counters = {item.attrib["type"]: item for item in report.findall("counter")}
failed = False
for name in ("LINE", "BRANCH", "INSTRUCTION", "METHOD", "CLASS"):
    counter = counters.get(name)
    if counter is None and name == "BRANCH":
        # Straight-line programs produce no measurable decisions.
        continue
    if counter is None:
        raise SystemExit(f"Missing JaCoCo counter: {name}")
    covered = int(counter.attrib["covered"])
    total = covered + int(counter.attrib["missed"])
    print(f"{name}: {covered}/{total}")
    failed |= total == 0 or covered * 100 < 95 * total
raise SystemExit(int(failed))
