#!/bin/sh
# Checks the crossfade timing, and what devices send each other, without a phone or simulator.
cd "$(dirname "$0")" && out=$(mktemp) && swiftc ../Sources/Fade.swift ../Sources/Shared.swift ../Phone/CoverColours.swift main.swift -o "$out" && "$out"; code=$?; rm -f "$out"; exit $code
