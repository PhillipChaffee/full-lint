#!/usr/bin/env bash
# Fails when a skill's templates/ copy drifts from the canonical config it
# mirrors. One source of truth per config; templates are install-time copies.
# The pairing is explicit because a template need not share the canonical
# file's basename.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
fail=0
while IFS=$'\t' read -r canonical template; do
	if [[ ! -f "$canonical" ]]; then
		echo "MISSING canonical: $canonical"
		fail=1
		continue
	fi
	if [[ ! -f "$template" ]]; then
		echo "MISSING template: $template"
		fail=1
		continue
	fi
	if ! cmp -s "$canonical" "$template"; then
		echo "DRIFTED: $template differs from $canonical"
		fail=1
	fi
done < <(
	cat <<'PAIRINGS'
python/ci.yml			python/init-python-repo/templates/ci.yml
python/run-gates.sh			python/init-python-repo/templates/run-gates.sh
python/.gitignore			python/init-python-repo/templates/.gitignore
python/.importlinter			python/init-python-repo/templates/.importlinter
python/.typos.toml			python/init-python-repo/templates/.typos.toml
shared/.markdownlint-cli2.jsonc			python/init-python-repo/templates/.markdownlint-cli2.jsonc
lychee.toml			python/init-python-repo/templates/lychee.toml
.gitleaks.toml			python/init-python-repo/templates/.gitleaks.toml
.jscpd.json			python/init-python-repo/templates/.jscpd.json
.yamllint.yaml			python/init-python-repo/templates/.yamllint.yaml
go/ci.yml			go/init-go-repo/templates/ci.yml
go/run-gates.sh			go/init-go-repo/templates/run-gates.sh
go/.typos.toml			go/init-go-repo/templates/.typos.toml
shared/.markdownlint-cli2.jsonc			go/init-go-repo/templates/.markdownlint-cli2.jsonc
lychee.toml			go/init-go-repo/templates/lychee.toml
.gitleaks.toml			go/init-go-repo/templates/.gitleaks.toml
.jscpd.json			go/init-go-repo/templates/.jscpd.json
.yamllint.yaml			go/init-go-repo/templates/.yamllint.yaml
typescript/.typos.toml			typescript/init-typescript-repo/templates/.typos.toml
shared/.markdownlint-cli2.jsonc			typescript/init-typescript-repo/templates/.markdownlint-cli2.jsonc
lychee.toml			typescript/init-typescript-repo/templates/lychee.toml
.gitleaks.toml			typescript/init-typescript-repo/templates/.gitleaks.toml
.jscpd.json			typescript/init-typescript-repo/templates/.jscpd.json
.yamllint.yaml			typescript/init-typescript-repo/templates/.yamllint.yaml
python/pyproject.toml			python/init-python-repo/templates/pyproject.toml
python/effective-lines-gate.sh			python/init-python-repo/templates/effective-lines-gate.sh
python/vulture-allowlist.py			python/init-python-repo/templates/vulture-allowlist.py
python/requirements.in			python/init-python-repo/templates/requirements.in
python/requirements-lock.txt			python/init-python-repo/templates/requirements-lock.txt
python/osv-scanner.toml			python/init-python-repo/templates/osv-scanner.toml
python/mutation.yml			python/init-python-repo/templates/mutation.yml
typescript/.dependency-cruiser.cjs		typescript/init-typescript-repo/templates/.dependency-cruiser.cjs
typescript/.prettierignore			typescript/init-typescript-repo/templates/.prettierignore
go/.golangci.yml			go/init-go-repo/templates/.golangci.yml
go/coverage-gate.sh			go/init-go-repo/templates/coverage-gate.sh
go/effective-lines-gate.sh			go/init-go-repo/templates/effective-lines-gate.sh
shell/ci.yml			shell/init-shell-repo/templates/ci.yml
shell/run-gates.sh			shell/init-shell-repo/templates/run-gates.sh
shell/coverage-gate.sh			shell/init-shell-repo/templates/coverage-gate.sh
shell/effective-lines-gate.sh			shell/init-shell-repo/templates/effective-lines-gate.sh
shell/ast-grep/header-comment.yml			shell/init-shell-repo/templates/ast-grep/header-comment.yml
shell/.shellcheckrc			shell/init-shell-repo/templates/.shellcheckrc
shell/.editorconfig			shell/init-shell-repo/templates/.editorconfig
shell/test/run_tests.sh			shell/init-shell-repo/templates/test/run_tests.sh
shell/src/greeter.sh			shell/init-shell-repo/templates/src/greeter.sh
shell/.typos.toml			shell/init-shell-repo/templates/.typos.toml
shared/.markdownlint-cli2.jsonc			shell/init-shell-repo/templates/.markdownlint-cli2.jsonc
lychee.toml			shell/init-shell-repo/templates/lychee.toml
.gitleaks.toml			shell/init-shell-repo/templates/.gitleaks.toml
.jscpd.json			shell/init-shell-repo/templates/.jscpd.json
.yamllint.yaml			shell/init-shell-repo/templates/.yamllint.yaml
swift/.swiftlint.yml	swift/init-swift-repo/templates/.swiftlint.yml
swift/coverage-gate.sh	swift/init-swift-repo/templates/coverage-gate.sh
swift/install-tools.sh	swift/init-swift-repo/templates/install-tools.sh
swift/run-gates.sh	swift/init-swift-repo/templates/run-gates.sh
swift/dependency-audit.resolved	swift/init-swift-repo/templates/dependency-audit.resolved
swift/ci.yml	swift/init-swift-repo/templates/ci.yml
swift/imports-gate.sh	swift/init-swift-repo/templates/imports-gate.sh
swift/dependency-gates.py	swift/init-swift-repo/templates/dependency-gates.py
lib/run.sh	swift/init-swift-repo/templates/.full-lint/lib/run.sh
lib/configs.sh	swift/init-swift-repo/templates/.full-lint/lib/configs.sh
lib/hygiene.sh	swift/init-swift-repo/templates/.full-lint/lib/hygiene.sh
shared/.markdownlint-cli2.jsonc	swift/init-swift-repo/templates/.full-lint/shared/.markdownlint-cli2.jsonc
.gitleaks.toml	swift/init-swift-repo/templates/.full-lint/.gitleaks.toml
.jscpd.json	swift/init-swift-repo/templates/.full-lint/.jscpd.json
.yamllint.yaml	swift/init-swift-repo/templates/.full-lint/.yamllint.yaml
lychee.toml	swift/init-swift-repo/templates/.full-lint/lychee.toml
tools/install.sh	swift/init-swift-repo/templates/.full-lint/install.sh
go/.typos.toml	swift/init-swift-repo/templates/.full-lint/.typos.toml
kotlin/run-gates.sh	kotlin/init-kotlin-repo/templates/run-gates.sh
kotlin/install-tools.sh	kotlin/init-kotlin-repo/templates/install-tools.sh
kotlin/coverage-gate.py	kotlin/init-kotlin-repo/templates/coverage-gate.py
kotlin/ci.yml	kotlin/init-kotlin-repo/templates/ci.yml
kotlin/android/license-evidence.json	kotlin/init-kotlin-repo/templates/license-evidence.json
kotlin/android/detekt.yml	kotlin/init-kotlin-repo/templates/detekt.yml
kotlin/android/gradle.lockfile	kotlin/init-kotlin-repo/templates/gradle.lockfile
kotlin/android/license-gate.py	kotlin/init-kotlin-repo/templates/license-gate.py
kotlin/android/build.gradle.kts	kotlin/init-kotlin-repo/templates/build.gradle.kts
kotlin/android/settings.gradle.kts	kotlin/init-kotlin-repo/templates/settings.gradle.kts
kotlin/android/buildscript-gradle.lockfile	kotlin/init-kotlin-repo/templates/buildscript-gradle.lockfile
kotlin/android/gradle.properties	kotlin/init-kotlin-repo/templates/gradle.properties
kotlin/android/notices/kxml-parser-license.txt	kotlin/init-kotlin-repo/templates/notices/kxml-parser-license.txt
kotlin/android/notices/jdom2-LICENSE.txt	kotlin/init-kotlin-repo/templates/notices/jdom2-LICENSE.txt
kotlin/android/notices/xmlpull-public-domain.txt	kotlin/init-kotlin-repo/templates/notices/xmlpull-public-domain.txt
kotlin/android/gradle/verification-metadata.xml	kotlin/init-kotlin-repo/templates/gradle/verification-metadata.xml
lib/run.sh	kotlin/init-kotlin-repo/templates/.full-lint/lib/run.sh
lib/configs.sh	kotlin/init-kotlin-repo/templates/.full-lint/lib/configs.sh
lib/hygiene.sh	kotlin/init-kotlin-repo/templates/.full-lint/lib/hygiene.sh
shared/.markdownlint-cli2.jsonc	kotlin/init-kotlin-repo/templates/.full-lint/shared/.markdownlint-cli2.jsonc
.gitleaks.toml	kotlin/init-kotlin-repo/templates/.full-lint/.gitleaks.toml
.jscpd.json	kotlin/init-kotlin-repo/templates/.full-lint/.jscpd.json
.yamllint.yaml	kotlin/init-kotlin-repo/templates/.full-lint/.yamllint.yaml
lychee.toml	kotlin/init-kotlin-repo/templates/.full-lint/lychee.toml
tools/install.sh	kotlin/init-kotlin-repo/templates/.full-lint/install.sh
go/.typos.toml	kotlin/init-kotlin-repo/templates/.full-lint/.typos.toml
.github/actionlint.yaml	swift/init-swift-repo/templates/.github/actionlint.yaml
swift/mutation-gate.sh	swift/init-swift-repo/templates/mutation-gate.sh
swift/unused-gate.py	swift/init-swift-repo/templates/unused-gate.py
kotlin/android/.gitattributes	kotlin/init-kotlin-repo/templates/.gitattributes
lib/native-scan.py	kotlin/init-kotlin-repo/templates/.full-lint/lib/native-scan.py
lib/native-scan.py	swift/init-swift-repo/templates/.full-lint/lib/native-scan.py
kotlin/file-size.py	kotlin/init-kotlin-repo/templates/file-size.py
swift/locked-resolution.py	swift/init-swift-repo/templates/locked-resolution.py
PAIRINGS
)

# A TypeScript repo gets these three by reference and the browser profile
# (typescript/init-typescript-repo/browser.py) copies them from templates/.
# The copies cannot be byte-identical: eslint.config.mjs may differ in its
# project root and tsconfig.json in its comments, and package.json must pin
# every tool the toolchain manifest pins, at the same version.
ts_templates=typescript/init-typescript-repo/templates
if ! diff -q -I '^ *projectService: ' -I '^ *tsconfigRootDir: ' typescript/eslint.config.mjs "$ts_templates/eslint.config.mjs" >/dev/null; then
	echo "DRIFTED: $ts_templates/eslint.config.mjs has other rules than typescript/eslint.config.mjs"
	fail=1
fi
if ! diff -q -I '^// ' typescript/scaffold/tsconfig.json "$ts_templates/tsconfig.json" >/dev/null; then
	echo "DRIFTED: $ts_templates/tsconfig.json has other settings than typescript/scaffold/tsconfig.json"
	fail=1
fi
dev_pins() {
	sed -n '/"devDependencies"/,/}/p' "$1" | grep -oE '"[^"]+": "[0-9][^"]*"' | sort
}
while read -r pin; do
	echo "DRIFTED: $ts_templates/package.json lacks the toolchain's $pin"
	fail=1
done < <(comm -23 <(dev_pins typescript/package.json) <(dev_pins "$ts_templates/package.json"))

# Cross-folder drift check: the hygiene install blocks and the license
# allow-list are intentionally shared across the three copy-model folder
# ci.yml files and the root dogfood workflow (jscpd ignores those globs and
# no pairing rows cross folders, so nothing else catches one folder's pin
# bumping while the others lag). Rust has no ci.yml any more: its pins live
# in tools/install.sh and its license list in lib/hygiene.sh, both checked
# below. Python's pip tools are filtered before comparing. shell/ is
# deliberately outside this check: its ci.yml drops the osv-scanner
# advisories and license gates (shell carries no lockfile manifest), so its
# install block and license list differ from the shared fingerprint by
# design.
fingerprint() {
	# Python's pip tools (installed from the hash-pinned lock) and all
	# pip/npm registry installs (which differ by folder by design) are
	# filtered before comparing.
	{ awk '/Install pinned hygiene tools/,/Spell check/' "$1" 2>/dev/null || true; } |
		{ grep -vE 'deptry|vulture|import-linter|pinned versions|pip install|npm install' || true; } |
		{ grep -vE '^[[:space:]]*#' || true; } |
		{ grep -vE '^[[:space:]]*(- name:|- run:|run: \|?)?[[:space:]]*$' || true; } |
		sed 's/^[[:space:]]*//' | sort | sha256sum | awk '{print $1}'
}
expected_license='MIT,Apache-2.0,ISC,BSD-3-Clause,BSD-2-Clause,MPL-2.0,PSF-2.0,Unicode-3.0,Python-2.0,Unlicense,CC0-1.0,0BSD,Apache-1.1,BSD-3-Clause-Clear,LGPL-3.0-only,BlueOak-1.0.0,CC-BY-3.0'
for f in .github/workflows/hygiene.yml python/ci.yml go/ci.yml "$ts_templates/ci.yml"; do
	fp="$(fingerprint "$f")"
	if [[ "$fp" != "$(fingerprint .github/workflows/hygiene.yml)" ]]; then
		echo "CROSS-FOLDER DRIFT: $f install block differs from .github/workflows/hygiene.yml"
		fail=1
	fi
	if ! grep -qF "$expected_license" "$f"; then
		echo "CROSS-FOLDER DRIFT: $f does not carry the shared license allow-list"
		fail=1
	fi
done
if ! grep -qF "$expected_license" lib/hygiene.sh; then
	echo "CROSS-FOLDER DRIFT: lib/hygiene.sh does not carry the shared license allow-list"
	fail=1
fi

# Runner drift: the shared hygiene gate entries (same names, same commands)
# must match across the copy-model folders' run-gates.sh files (rust's and
# typescript's live in lib/hygiene.sh); per-language entries
# are filtered out by name. shell/ is outside this check for the same
# manifest-less reason: its runner has no advisories or license-check
# entries to fingerprint.
# The fingerprint covers only the gates every runner genuinely shares;
# advisories/license-check are absent in shell by documented decision, and
# the shell-lint/shell-format commands are per-folder shapes.
runner_fingerprint() {
	grep -E '^add "(spell-check|markdown-lint|link-check|secret-scan|duplication|workflow-yaml-lint|workflow-lint)" ' "$1" |
		sed 's/^[[:space:]]*//' |
		tr -d "\042\047\134" |
		sort | sha256sum | awk '{print $1}'
}
for f in python/run-gates.sh go/run-gates.sh "$ts_templates/run-gates.sh" shell/run-gates.sh; do
	if [[ "$(runner_fingerprint "$f")" != "$(runner_fingerprint python/run-gates.sh)" ]]; then
		echo "CROSS-FOLDER DRIFT: $f hygiene gate entries differ from python/run-gates.sh"
		fail=1
	fi
done

# Pin drift: tools/install.sh is what consumers install from, and hygiene.yml
# keeps its own install block. Every
# version, registry pin and sha256 digest in that block must appear verbatim
# in the script, so a bump in one place without the other fails here.
while read -r pin; do
	if ! grep -qF -- "$pin" tools/install.sh; then
		echo "PIN DRIFT: $pin is in .github/workflows/hygiene.yml but not in tools/install.sh"
		fail=1
	fi
done < <(
	awk '/Install pinned hygiene tools/,/Spell check/' .github/workflows/hygiene.yml |
		grep -oE '[A-Z_]+_VERSION=[^[:space:]]+|[0-9a-f]{64}|[a-z0-9-]+@[0-9][0-9.]*|yamllint==[0-9.]+' |
		sed -E 's/^markdownlint-cli2@/MARKDOWNLINT_VERSION=/; s/^jscpd@/JSCPD_VERSION=/; s/^yamllint==/YAMLLINT_VERSION=/'
)

exit $fail
