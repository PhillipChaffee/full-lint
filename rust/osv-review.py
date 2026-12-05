"""Reconcile exact reviewed Cargo.lock findings from a complete OSV scan."""

import datetime
import json
from pathlib import Path
import subprocess
import sys
import tomllib


def indexed(rows, fields):
    """Reject repeated review coordinates instead of replacing an earlier decision."""
    result = {}
    for row in rows:
        key = tuple(row[field] for field in fields)
        if key in result:
            raise ValueError(f"Duplicate dependency review: {key}")
        result[key] = row
    return result


def lock_inventories():
    """Read Cargo and npm inventories from each nonignored lockfile in the checkout."""
    paths = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--others",
                                     "--exclude-standard"]).decode().split("\0")
    result = {}
    for raw in filter(None, paths):
        path = Path(raw)
        if path.name in {"Cargo.lock", "package-lock.json", "npm-shrinkwrap.json"} and not path.resolve().is_relative_to(Path.cwd()):
            raise ValueError(f"Lockfile outside the checkout: {path}")
        if path.name == "Cargo.lock":
            entries = tomllib.loads(path.read_text())["package"]
            packages = {("crates.io", n, v): item for (n, v), item in
                        indexed(entries, ["name", "version"]).items()}
        elif path.name in {"package-lock.json", "npm-shrinkwrap.json"}:
            lock = json.loads(path.read_text())
            packages = {}
            for key, item in lock["packages"].items():
                if not key or "node_modules/" not in key:
                    continue
                if item.get("link"):
                    item = lock["packages"][item["resolved"]]
                name = item.get("name", key.rsplit("node_modules/", 1)[-1])
                packages[("npm", name, item["version"])] = item
        else:
            continue
        result[path.resolve()] = packages
    if Path("Cargo.lock").resolve() not in result:
        raise ValueError("Missing root Cargo.lock inventory")
    return result


def review(report, policy, deny, inventories, today, mode):
    """Check every finding and reject incomplete or unrecognized scanner results."""
    rust_lock = Path("Cargo.lock").resolve()
    licenses = indexed(policy.get("license", []), ["name", "version", "spdx"])
    maintenance = indexed(policy.get("maintenance", []), ["name", "version", "id"])
    allowed = set(deny["licenses"]["allow"])
    exceptions = {row["crate"]: row["allow"] for row in deny["licenses"].get("exceptions", [])}
    observed = {}
    failures = []
    findings = 0
    for source in report["results"]:
        path = Path(source["source"]["path"]).resolve()
        if path not in inventories or path in observed:
            raise ValueError(f"Unexpected or duplicate OSV source: {path}")
        observed[path] = set()
        for item in source["packages"]:
            package = item["package"]
            key = (package["name"], package["version"])
            coordinate = (package["ecosystem"], *key)
            observed[path].add(coordinate)
            entry = inventories[path].get(coordinate, {})
            release = entry if path == rust_lock and coordinate[0] == "crates.io" else {}
            local_cargo = coordinate[0] == "crates.io" and entry and not entry.get("source") and not entry.get("checksum")
            if mode == "licenses" and not local_cargo:
                evidence = item.get("licenses")
                if not isinstance(evidence, list) or not evidence or not all(
                    isinstance(value, str) and value.strip() and value not in ("UNKNOWN", "NOASSERTION")
                    for value in evidence
                ):
                    failures.append(f"Missing registry license evidence: {coordinate}")
            for spdx in item.get("license_violations", []):
                findings += 1
                row = licenses.get((*key, spdx), {})
                permitted = allowed.union(exceptions.get(f"{key[0]}@={key[1]}", []))
                if (not release.get("checksum") or row.get("checksum") != release["checksum"]
                        or item.get("licenses") != [spdx] or spdx not in permitted):
                    failures.append(f"Unreviewed license: {package} {spdx}")
                else:
                    print(f"Reviewed Rust license: {key} {spdx}")
            for advisory in item.get("vulnerabilities", []):
                findings += 1
                advisory_id = advisory["id"]
                row = maintenance.get((*key, advisory_id), {})
                affected = advisory["affected"]
                informational = bool(affected) and all(
                    entry.get("database_specific", {}).get("informational") == "unmaintained"
                    and not entry.get("database_specific", {}).get("cvss")
                    and not entry.get("severity")
                    and entry["package"]["name"] == key[0]
                    and entry["package"]["ecosystem"] == "crates.io"
                    for entry in affected
                )
                if (not release.get("checksum") or row.get("checksum") != release["checksum"]
                        or not informational or advisory.get("severity")
                        or today >= row.get("expires", datetime.date.min)):
                    failures.append(f"Unreviewed advisory: {package} {advisory_id}")
                else:
                    print(f"Reviewed unmaintained release: {key} {advisory_id} expires {row['expires']}")
    if observed != {path: set(entries) for path, entries in inventories.items()}:
        failures.append("OSV did not return the complete checkout lockfile inventories")
    if failures:
        raise ValueError("\n".join(failures))
    return findings


def main():
    """Propagate scanner infrastructure errors and validate finding-only status."""
    raw, code, config, mode = sys.argv[1:]
    if mode not in {"licenses", "advisories"}:
        raise SystemExit("Unknown OSV scan mode")
    if code not in {"0", "1"}:
        raise SystemExit(f"OSV scanner failed with status {code}")
    read = lambda name: tomllib.loads(Path(name).read_text())
    count = review(json.loads(Path(raw).read_text()), read("full-lint-rust-osv.toml"),
                   read(config), lock_inventories(), datetime.date.today(), mode)
    if code == "1" and not count:
        raise SystemExit("OSV returned failure without a reported finding")


if __name__ == "__main__":
    main()
