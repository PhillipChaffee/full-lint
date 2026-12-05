"""Check the complete Gradle lock and apply checksum- and scope-bound license evidence."""

import hashlib
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def verified_artifacts(path):
    """Accept the strict SHA-256-only Gradle verification dialect of this profile."""
    prefix = "{https://schema.gradle.org/dependency-verification}"
    root = ET.parse(path).getroot()
    if root.tag != prefix + "verification-metadata" or [c.tag for c in root] != [
        prefix + "configuration", prefix + "components"
    ]:
        raise ValueError("Unexpected Gradle verification document")
    config, components = root
    if config.attrib or components.attrib or [
        (c.tag, c.text, c.attrib, len(c)) for c in config
    ] != [(prefix + "verify-metadata", "true", {}, 0),
          (prefix + "verify-signatures", "false", {}, 0)]:
        raise ValueError("Unexpected Gradle verification trust policy")
    fingerprints = {}
    for component in components:
        if component.tag != prefix + "component" or set(component.attrib) != {"group", "name", "version"}:
            raise ValueError("Invalid verified component")
        coordinate = ":".join(component.attrib[key] for key in ("group", "name", "version"))
        if coordinate in fingerprints or not len(component):
            raise ValueError(f"Duplicate or empty component: {coordinate}")
        artifacts = {}
        for artifact in component:
            if artifact.tag != prefix + "artifact" or set(artifact.attrib) != {"name"} or len(artifact) != 1:
                raise ValueError(f"Unexpected artifact verification in {coordinate}")
            name = artifact.attrib["name"]
            digest, = artifact
            value = digest.get("value", "")
            if (name in artifacts or digest.tag != prefix + "sha256" or len(digest)
                    or set(digest.attrib) - {"value", "origin"}
                    or not re.fullmatch("[0-9a-f]{64}", value)):
                raise ValueError(f"Unexpected trusted digest for {coordinate}: {name}")
            artifacts[name] = [value]
        fingerprints[coordinate] = artifacts
    return fingerprints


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
    fingerprints = verified_artifacts(verification)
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
