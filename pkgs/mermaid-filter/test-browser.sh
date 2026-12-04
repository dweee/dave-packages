set -euo pipefail

wrapper=$1
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
export APP="$testdir/Spotlight Apps/Brave Browser.app"
browser="$APP/Contents/MacOS/Brave Browser"
mkdir -p "${browser%/*}" "$testdir/bin"
touch "$browser"
chmod +x "$browser"

printf '#!%s\n' "$(command -v bash)" > "$testdir/bin/mdfind"
cat >> "$testdir/bin/mdfind" <<'MOCK'
printf '%s\n' "$1" >> "$QUERY_LOG"
if [ "$#" = 1 ] && [ "$1" = "kMDItemCFBundleIdentifier == 'com.brave.Browser'" ]; then
  printf '%s\n' "/missing/Brave Browser.app" "$APP"
fi
MOCK
chmod +x "$testdir/bin/mdfind"
export PATH="$testdir/bin:$PATH" QUERY_LOG="$testdir/queries"

# Observe the environment received by the installed Node CLI.
cat > "$testdir/probe.cjs" <<'JS'
process.stdout.write(process.env.PUPPETEER_EXECUTABLE_PATH || "");
process.exit(0);
JS
export NODE_OPTIONS="--require=$testdir/probe.cjs"
unset PUPPETEER_EXECUTABLE_PATH
[[ $("$wrapper") == "$browser" ]]
grep -Fx "kMDItemCFBundleIdentifier == 'com.brave.Browser'" "$QUERY_LOG"
: > "$QUERY_LOG"
export PUPPETEER_EXECUTABLE_PATH="$testdir/my browser"
[[ $("$wrapper") == "$PUPPETEER_EXECUTABLE_PATH" ]]
[[ ! -s $QUERY_LOG ]]
