#!/usr/bin/env bash
# Builds the Angular application, with lint and tests.
# Run alone:  bash deploy/local/2_build_frontend.sh
. "$(dirname "$0")/lib.sh"

intro "Installs the npm packages, runs lint and tests, builds for production."

# -----------------------------------------------------------------------------
# Build the frontend. "npm ci" installs exactly what package-lock.json says
# -----------------------------------------------------------------------------
[ -f "$FRONTEND_DIR/angular.json" ] || die "no angular.json in FRONTEND_DIR=$FRONTEND_DIR"
step "Frontend: install, lint, test, build"
cd "$FRONTEND_DIR"
if explain "Install the npm packages" \
    "ci installs exactly the versions of package-lock.json, so every machine builds the same" \
    "npm ci"; then
  npm ci
fi
if explain "Check the code style and common mistakes" \
    "lint finds errors in seconds, before the longer tests and build" \
    "npm run lint"; then
  npm run lint
fi
if [ "${SKIP_TESTS:-no}" = yes ]; then
  warn "Frontend tests SKIPPED."
elif explain "Run the frontend tests" \
    "a failing test stops here, before a broken version reaches the server" \
    "npm test -- --watch=false"; then
  npm test -- --watch=false
fi
if explain "Build the web files for production" \
    "the old result is removed, then Angular compiles small files with production settings" \
    "rm -rf dist; npx ng build --configuration production"; then
  rm -rf dist
  npx ng build --configuration production
fi
[ -f "$FRONTEND_DIST/$FRONTEND_INDEX" ] || die "$FRONTEND_DIST/$FRONTEND_INDEX not found: check project.conf"
finish "Web files built in $FRONTEND_DIR/$FRONTEND_DIST." "bash deploy/local/3_send_to_vm.sh"
