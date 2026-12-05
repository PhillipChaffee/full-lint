"""Check the complete Gradle lock and apply checksum- and scope-bound license evidence."""

import hashlib
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def main():
    """Require complete scans and reject every unmatched finding."""
    report, lock, verification = map(Path, sys.argv[1:])
    policy_dir = Path(__file__).resolve().parent
    rules = json.loads((policy_dir / "license-evidence.json").read_text())
    for name, checksum in rules["notice_sha256"].items():
        if hashlib.sha256((policy_dir / name).read_bytes()).hexdigest() != checksum:
            raise ValueError(f"Changed upstream license notice: {name}")
    scopes = {}
    expected = {}
    for source in (lock, lock.with_name("buildscript-gradle.lockfile")):
        coordinates = set()
        for line in source.read_text().splitlines():
            if line and not line.startswith(("#", "empty=")):
                coordinate, configuration = line.split("=", 1)
                coordinates.add(coordinate)
                scopes.setdefault(coordinate, set()).update(
                    source.name + ":" + scope for scope in configuration.split(",")
                )
        expected[source.resolve()] = coordinates
    document = ET.parse(verification)
    fingerprints = {}
    for component in document.findall(".//{*}component"):
        coordinate = ":".join(component.attrib[key] for key in ("group", "name", "version"))
        fingerprints[coordinate] = {
            artifact.attrib["name"]: sorted(x.attrib["value"] for x in artifact.findall("{*}sha256"))
            for artifact in component.findall("{*}artifact")
        }
    expected[verification.resolve()] = set(fingerprints)
    scanned = set()
    seen = set()
    for result in json.loads(report.read_text())["results"]:
        source = Path(result["source"]["path"]).resolve()
        if source not in expected or source in scanned:
            raise ValueError(f"Unexpected scan source: {source}")
        scanned.add(source)
        source_coordinates = set()
        for item in result["packages"]:
            package = item["package"]
            coordinate = package["name"] + ":" + package["version"]
            if package["ecosystem"] != "Maven" or coordinate not in expected[source]:
                raise ValueError(f"Unexpected OSV package: {coordinate}")
            if not item.get("licenses"):
                raise ValueError(f"Missing license identification: {coordinate}")
            seen.add(coordinate)
            source_coordinates.add(coordinate)
            if item.get("vulnerabilities"):
                raise ValueError(f"Advisory in {coordinate}")
            finding = sorted(item.get("license_violations", []))
            rule = rules["artifacts"].get(coordinate)
            if rule is None:
                if finding:
                    raise ValueError(f"Unapproved license in {coordinate}: {finding}")
                continue
            actual_scopes = scopes.get(coordinate)
            if actual_scopes is None:
                names = fingerprints[coordinate]
                if not names or not all(name.endswith((".pom", ".module")) for name in names):
                    raise ValueError(f"Unlocked binary: {coordinate}")
                actual_scopes = {"verification metadata only (POM or module descriptor)"}
            if not actual_scopes <= set(rule["configurations"]):
                raise ValueError(f"Unapproved dependency scope: {coordinate}")
            if fingerprints.get(coordinate) != rule["verified_artifacts"]:
                raise ValueError(f"Artifact checksum mismatch: {coordinate}")
            if finding and finding != rule["osv_finding"]:
                raise ValueError(f"Unrecognized license finding: {coordinate}")
        if source_coordinates != expected[source]:
            raise ValueError(f"Incomplete scan: {source}")
    if not seen or scanned != expected.keys():
        raise ValueError("OSV did not account for every Gradle lock entry")
    print(f"Checked {len(seen)} locked coordinates and their license scopes")


if __name__ == "__main__":
    main()
