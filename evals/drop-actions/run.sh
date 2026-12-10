#!/bin/sh
# Builds the planner with a small runner and scores it on cases.json, using this Mac's on-device model
set -e
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../../boringNotch/components/DropActions"
out=$(mktemp -d)
swiftc -O -parse-as-library "$src/DropActionModels.swift" "$src/DropActionPlanner.swift" "$here/run.swift" -o "$out/eval"
"$out/eval" "$here/cases.json"
