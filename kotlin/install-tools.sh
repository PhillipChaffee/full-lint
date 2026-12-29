#!/usr/bin/env bash
# Install the pinned, self-contained JVM analysis tools and Gradle distribution.
set -euo pipefail
dest=${1:?missing destination directory}
mkdir -p "$dest"
download() {
	local url=$1 file=$2 digest=$3
	curl -fsSL "$url" -o "$dest/$file"
	echo "$digest  $dest/$file" | shasum -a 256 -c -
}
download https://repo.maven.apache.org/maven2/io/gitlab/arturbosch/detekt/detekt-cli/1.23.8/detekt-cli-1.23.8-all.jar detekt.jar 3afe89a11120303c73c9bdda3d8fe558dd9070a6937d27819ddc04b275381245
download https://repo.maven.apache.org/maven2/com/pinterest/ktlint/ktlint-cli/1.8.0/ktlint-cli-1.8.0-all.jar ktlint.jar 369ad2b789f95a011f807e1fcb690ccef80bd7cd014fd139e73ae82dcc0baeab
download https://services.gradle.org/distributions/gradle-9.6.0-bin.zip gradle.zip bbaeb2fef8710818cf0e261201dab964c572f92b942812df0c3620d62a529a01
unzip -qo "$dest/gradle.zip" -d "$dest"
