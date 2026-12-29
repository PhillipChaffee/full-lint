"""Check the locked SwiftPM dependency graph, its advisories and checkout licenses."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlparse


def run(*args):
    """Return successful command output and propagate tool failures."""
    return subprocess.check_output(args, text=True)


def visit(node):
    """Yield the resolved checkout for every direct and transitive dependency."""
    for dep in node["dependencies"]:
        yield Path(dep["path"]).resolve()
        yield from visit(dep)


with tempfile.TemporaryDirectory() as build:
    graph = json.loads(run("swift", "package", "--scratch-path", build,
                           "--force-resolved-versions", "show-dependencies", "--format", "json"))
    dependencies = sorted(set(visit(graph)))
    if not dependencies:
        print("SwiftPM resolved zero external packages")
        sys.exit(0)
    if not Path("Package.resolved").is_file():
        sys.exit("Missing Package.resolved for dependency-bearing adapter")
    report = json.loads(run("trivy", "fs", "--scanners", "vuln", "--exit-code", "1",
                            "--list-all-pkgs", "--format", "json", "."))
    pins = json.loads(Path("Package.resolved").read_text())["pins"]
    expected = set()
    for pin in pins:
        location = urlparse(pin["location"])
        package = (location.netloc + location.path).removesuffix(".git").casefold()
        expected.add((package, pin["state"]["version"]))
    measured = {
        (package["Name"].casefold(), package["Version"])
        for result in report.get("Results", [])
        if result.get("Type") == "swift" and result["Target"] == "Package.resolved"
        for package in result.get("Packages", [])
    }
    if not expected or measured != expected:
        sys.exit("Swift advisory scan differs from Package.resolved")
    allowed = set(sys.argv[1].split(","))
    for checkout in dependencies:
        report = json.loads(run("trivy", "fs", "--scanners", "license", "--license-full",
                                "--format", "json", str(checkout)))
        licenses = {entry["Name"] for result in report.get("Results", [])
                    for entry in result.get("Licenses", [])}
        if not licenses or not licenses <= allowed:
            sys.exit(f"License identification failed for {checkout.name}: {sorted(licenses)}")
        print(checkout.name, sorted(licenses))
