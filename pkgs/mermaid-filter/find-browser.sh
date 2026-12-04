# Sourced by the mermaid-filter wrapper at runtime.
if [[ -n ${PUPPETEER_EXECUTABLE_PATH:-} ]]; then
  return
fi

if command -v mdfind >/dev/null 2>&1; then
  for bid in com.google.Chrome com.google.Chrome.canary com.microsoft.Edge \
    org.chromium.Chromium com.brave.Browser com.vivaldi.Vivaldi \
    company.thebrowser.Browser com.operasoftware.Opera ru.yandex.desktop.yandex-browser; do
    while IFS= read -r app; do
      [[ -n $app ]] || continue
      name=${app##*/}
      candidate="$app/Contents/MacOS/${name%.app}"
      if [[ -f $candidate && -x $candidate ]]; then
        export PUPPETEER_EXECUTABLE_PATH="$candidate"
        return
      fi
    done < <(mdfind "kMDItemCFBundleIdentifier == '$bid'")
  done
fi

for name in "Google Chrome" "Google Chrome Canary" "Microsoft Edge" Chromium "Brave Browser" Vivaldi Arc Opera; do
  candidate="/Applications/$name.app/Contents/MacOS/$name"
  if [[ -f $candidate && -x $candidate ]]; then
    export PUPPETEER_EXECUTABLE_PATH="$candidate"
    return
  fi
done

if [[ -n ${HOME:-} ]]; then
  for name in "Brave Browser" "Google Chrome" "Microsoft Edge" Chromium; do
    candidate="$HOME/Applications/Home Manager Apps/$name.app/Contents/MacOS/$name"
    if [[ -f $candidate && -x $candidate ]]; then
      export PUPPETEER_EXECUTABLE_PATH="$candidate"
      return
    fi
  done
fi

for name in chromium chromium-browser google-chrome google-chrome-stable; do
  if candidate=$(command -v "$name"); then
    export PUPPETEER_EXECUTABLE_PATH="$candidate"
    return
  fi
done
