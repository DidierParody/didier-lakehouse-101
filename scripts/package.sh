#!/usr/bin/env bash
# Builds deployable artifacts into dist/:
#   dist/glue/jobs/<job>.py     every src/jobs/<layer>/*.py, flat (Glue reads s3://<scripts-bucket>/glue/jobs/<job>.py)
#   dist/glue/shared.zip        src/shared, for the jobs' --extra-py-files
#   dist/glue/jars/postgresql.jar  Postgres JDBC driver, for extract_neon's --extra-jars
#   dist/lambdas/<name>.zip     src/lambdas/<name>/ + src/shared + its requirements.txt (deployed by Terraform)
#
# Usage: scripts/package.sh            (env: LAMBDA_PYTHON_VERSION, default 3.13)
set -euo pipefail
shopt -s nullglob

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/src"
DIST="$ROOT/dist"
BUILD="$DIST/.build"
LAMBDA_PYTHON_VERSION="${LAMBDA_PYTHON_VERSION:-3.13}"
PY="$(command -v python3 || command -v python)"

# Zips the *contents* of $2 into $1 (python, because `zip` isn't on every machine).
# Fixed timestamps/permissions: same sources -> same zip hash, so Terraform only
# redeploys a Lambda when its code actually changed.
zip_dir() {
  (cd "$2" && "$PY" -c 'import sys, zipfile, pathlib
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(pathlib.Path(".").rglob("*")):
        if "__pycache__" in p.parts or p.is_dir():
            continue
        info = zipfile.ZipInfo(p.as_posix(), date_time=(1980, 1, 1, 0, 0, 0))
        info.external_attr = 0o644 << 16
        z.writestr(info, p.read_bytes(), zipfile.ZIP_DEFLATED)' "$1")
}

rm -rf "$DIST"
mkdir -p "$DIST/glue/jobs" "$DIST/lambdas" "$BUILD"

# --- Glue jobs ---
for job in "$SRC"/jobs/*/*.py; do
  name="$(basename "$job")"
  if [[ -e "$DIST/glue/jobs/$name" ]]; then
    echo "ERROR: two jobs named $name; Glue job scripts must have unique names" >&2
    exit 1
  fi
  cp "$job" "$DIST/glue/jobs/$name"
  echo "glue job:   glue/jobs/$name"
done

# Postgres JDBC driver for extract_neon (--extra-jars). Pinned + checksummed: CI must not ship a tampered jar.
PGJDBC_VERSION="42.7.15"
PGJDBC_SHA256="9776fca62dfc84f312d5c1aff9791f6f3cf56d518a8eca4a3a8dca7a95ef8881"
mkdir -p "$DIST/glue/jars"
curl -fsSL -o "$DIST/glue/jars/postgresql.jar" \
  "https://repo1.maven.org/maven2/org/postgresql/postgresql/$PGJDBC_VERSION/postgresql-$PGJDBC_VERSION.jar"
echo "$PGJDBC_SHA256  $DIST/glue/jars/postgresql.jar" | sha256sum -c --quiet -
echo "glue jar:   glue/jars/postgresql.jar ($PGJDBC_VERSION)"

# src/shared holds no files yet, and git doesn't keep empty folders, so it may be missing
if [[ -d "$SRC/shared" ]]; then
  mkdir -p "$BUILD/glue-shared"
  cp -r "$SRC/shared" "$BUILD/glue-shared/shared"
  zip_dir "$DIST/glue/shared.zip" "$BUILD/glue-shared"
  echo "glue lib:   glue/shared.zip"
fi

# --- Lambdas ---
for dir in "$SRC"/lambdas/*/; do
  name="$(basename "$dir")"
  pkg="$BUILD/lambda-$name"
  mkdir -p "$pkg"
  cp -r "$dir". "$pkg/"
  if [[ -d "$SRC/shared" ]]; then cp -r "$SRC/shared" "$pkg/shared"; fi
  if [[ -f "$dir/requirements.txt" ]]; then
    # Linux wheels: Lambda runs on Amazon Linux whatever OS builds the package
    "$PY" -m pip install --quiet --disable-pip-version-check --no-warn-conflicts -r "$dir/requirements.txt" --target "$pkg" \
      --platform manylinux2014_x86_64 --implementation cp \
      --python-version "$LAMBDA_PYTHON_VERSION" --only-binary=:all:
  fi
  # Console-script launchers (random .exe on Windows) and pip's RECORD aren't needed at runtime
  rm -rf "$pkg/requirements.txt" "$pkg/bin"
  find "$pkg" -path "*.dist-info/RECORD" -delete
  zip_dir "$DIST/lambdas/$name.zip" "$pkg"
  echo "lambda:     lambdas/$name.zip"
done

rm -rf "$BUILD"
echo "done -> $DIST"
