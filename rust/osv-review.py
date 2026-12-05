"""Reconcile exact reviewed Cargo.lock findings from a complete OSV scan."""

import datetime
import json
from pathlib import Path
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


def review(report, policy, deny, lock, today):
    """Check every finding and reject incomplete or unrecognized scanner results."""
    rust_lock = Path("Cargo.lock").resolve()
    releases = indexed(lock["package"], ["name", "version"])
    licenses = indexed(policy.get("license", []), ["name", "version", "spdx"])
    maintenance = indexed(policy.get("maintenance", []), ["name", "version", "id"])
    allowed = set(deny["licenses"]["allow"])
    exceptions = {row["crate"]: row["allow"] for row in deny["licenses"].get("exceptions", [])}
    observed = set()
    failures = []
    findings = 0
    for source in report["results"]:
        root_lock = Path(source["source"]["path"]).resolve() == rust_lock
        for item in source["packages"]:
            package = item["package"]
            key = (package["name"], package["version"])
            root_graph = root_lock and package["ecosystem"] == "crates.io"
            release = releases.get(key, {}) if root_graph else {}
            if root_graph:
                observed.add(key)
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
    if observed != set(releases):
        failures.append("OSV did not return the complete root Cargo.lock inventory")
    if failures:
        raise ValueError("\n".join(failures))
    return findings


def main():
    """Propagate scanner infrastructure errors and validate finding-only status."""
    raw, code, config = sys.argv[1:]
    if code not in {"0", "1"}:
        raise SystemExit(f"OSV scanner failed with status {code}")
    read = lambda name: tomllib.loads(Path(name).read_text())
    count = review(json.loads(Path(raw).read_text()), read("full-lint-rust-osv.toml"),
                   read(config), read("Cargo.lock"), datetime.date.today())
    if code == "1" and not count:
        raise SystemExit("OSV returned failure without a reported finding")


if __name__ == "__main__":
    main()
