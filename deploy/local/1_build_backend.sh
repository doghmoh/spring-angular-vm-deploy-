#!/usr/bin/env bash
# Builds the jar, with tests.
# Run alone:  bash deploy/local/1_build_backend.sh
. "$(dirname "$0")/lib.sh"

intro "Builds the jar and runs the tests. A failing test stops here."

# -----------------------------------------------------------------------------
# Build the backend. Tests run: a failing test stops the deployment
# -----------------------------------------------------------------------------
[ -f "$BACKEND_DIR/pom.xml" ] || die "no pom.xml in BACKEND_DIR=$BACKEND_DIR"
step "Backend: clean package, with tests"
cd "$BACKEND_DIR"
if [ "${SKIP_TESTS:-no}" = yes ]; then
  warn "Backend tests SKIPPED."
  if explain "Build the backend jar without tests" \
      "clean removes the old build, package compiles and makes one runnable jar" "mvnw -B clean package -DskipTests"; then
    sh ./mvnw -B clean package -DskipTests
  fi
elif explain "Build and test the backend jar" \
    "clean removes the old build, package compiles, tests and makes one runnable jar" "mvnw -B clean package"; then
  sh ./mvnw -B clean package
fi
jars=(target/*.jar)
[ ${#jars[@]} -eq 1 ] && [ -f "${jars[0]}" ] || die "expected exactly one jar in $BACKEND_DIR/target"
finish "Jar built in $BACKEND_DIR/target." "bash deploy/local/2_build_frontend.sh"
