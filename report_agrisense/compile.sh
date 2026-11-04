#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
# three passes: table of contents, list of figures/tables and longtable widths
for pass in 1 2 3; do
  pdflatex -interaction=nonstopmode Main.tex > /dev/null
done
grep "Output written" Main.log
echo "Report generated successfully: Main.pdf"
