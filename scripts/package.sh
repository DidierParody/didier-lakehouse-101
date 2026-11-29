#!/usr/bin/env bash
# Builds deployable artifacts into dist/:
#   dist/glue/jobs/<job>.py     every src/jobs/<layer>/*.py, flat (Glue reads s3://<scripts-bucket>/glue/jobs/<job>.py)
#   dist/glue/shared.zip        src/shared, for the jobs' --extra-py-files
#   dist/lambdas/<name>.zip     src/lambdas/<name>/ + src/shared + its requirements.txt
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

# Zips the *contents* of $2 into $1 (python, because `zip` isn't on every machine)
zip_dir() {
  (cd "$2" && "$PY" -c 'import sys, zipfile, pathlib
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(pathlib.Path(".").rglob("*")):
        if "__pycache__" not in p.parts:
            z.write(p)' "$1")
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

mkdir -p "$BUILD/glue-shared"
cp -r "$SRC/shared" "$BUILD/glue-shared/shared"
zip_dir "$DIST/glue/shared.zip" "$BUILD/glue-shared"
echo "glue lib:   glue/shared.zip"

# --- Lambdas ---
for dir in "$SRC"/lambdas/*/; do
  name="$(basename "$dir")"
  pkg="$BUILD/lambda-$name"
  mkdir -p "$pkg"
  cp -r "$dir". "$pkg/"
  cp -r "$SRC/shared" "$pkg/shared"
  if [[ -f "$dir/requirements.txt" ]]; then
    # Linux wheels: Lambda runs on Amazon Linux whatever OS builds the package
    "$PY" -m pip install --quiet --disable-pip-version-check -r "$dir/requirements.txt" --target "$pkg" \
      --platform manylinux2014_x86_64 --implementation cp \
      --python-version "$LAMBDA_PYTHON_VERSION" --only-binary=:all:
  fi
  rm -f "$pkg/requirements.txt"
  zip_dir "$DIST/lambdas/$name.zip" "$pkg"
  echo "lambda:     lambdas/$name.zip"
done

rm -rf "$BUILD"
echo "done -> $DIST"
