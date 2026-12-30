#!/bin/sh
# Checks the crossfade timing without a phone or simulator.
cd "$(dirname "$0")" && out=$(mktemp) && swiftc ../Sources/Fade.swift main.swift -o "$out" && "$out"; code=$?; rm -f "$out"; exit $code
