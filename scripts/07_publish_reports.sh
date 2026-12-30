#!/usr/bin/env bash
# Renders the reports and publishes them to GitHub Pages
# (https://soytrap.github.io/kbo-analytics/), from the gh-pages branch.
#
#   bash scripts/07_publish_reports.sh            render, check, then publish
#   bash scripts/07_publish_reports.sh --no-push  render into _site/ only, to look first
#
# The reports read data/kbo.duckdb, so run scripts 01-06 first; the catcher
# report reads data/fielding_test.rds, made by script 10. The scouting
# board renders with mlb_stats=false: its public tables show the model's
# predictions but not each pitcher's Triple-A and MLB numbers, because MLB's
# terms allow only individual, non-commercial, non-bulk use of its data.
# gh-pages holds one commit, the latest site, replaced on every publish.
set -euo pipefail
cd "$(dirname "$0")/.."

QUARTO="${QUARTO:-$(command -v quarto || echo /Applications/RStudio.app/Contents/Resources/app/quarto/bin/quarto)}"
reports=(foreign-pitchers-first-look foreign-pitchers-model scouting-board-2027 scouting-board-backtest kbo-catchers-2026 2025-pythag-luck)

rm -rf _site && mkdir -p _site
for r in "${reports[@]}"; do
  echo "Rendering $r"
  if [[ $r == scouting-board-2027 ]]; then
    # Quarto's --output breaks with embed-resources, so render the public
    # version in place and put back the full local one afterwards.
    [[ -f "analysis/$r.html" ]] && mv "analysis/$r.html" "_site/$r-full.html"
    "$QUARTO" render "analysis/$r.qmd" -P mlb_stats:false --quiet
    mv "analysis/$r.html" "_site/$r.html"
    [[ -f "_site/$r-full.html" ]] && mv "_site/$r-full.html" "analysis/$r.html"
  else
    "$QUARTO" render "analysis/$r.qmd" --quiet
    cp "analysis/$r.html" "_site/$r.html"
  fi
done
cp site/index.html _site/index.html
touch _site/.nojekyll

# Nothing from this machine goes out: no local paths or user names.
if grep -l -E "/Users/|$(whoami)@|$(hostname -s)" _site/*.html; then
  echo "Stopped: the files above contain a local path or name." >&2
  exit 1
fi

if [[ ${1:-} == --no-push ]]; then
  echo "Built _site/ (open _site/index.html). Not published."
  exit 0
fi

url=$(git remote get-url origin)
name=$(git config user.name)
email=$(git config user.email)
built_from=$(git rev-parse --short HEAD)
tmp=$(mktemp -d)
cp -R _site/. "$tmp/"
git -C "$tmp" init -q -b gh-pages
git -C "$tmp" add -A
git -C "$tmp" -c user.name="$name" -c user.email="$email" \
  commit -q -m "Publish the reports, built from $built_from"
git -C "$tmp" push -q -f "$url" gh-pages
rm -rf "$tmp"
echo "Published. GitHub Pages updates in a minute or two: https://soytrap.github.io/kbo-analytics/"
