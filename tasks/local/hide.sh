#!/bin/bash
# builds data/local/hide.dylib (Intel + Apple chips) from hide.m
cd "$(dirname "$0")" && clang -dynamiclib -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -framework AppKit -framework Carbon -framework CoreGraphics \
	-o ../../data/local/hide.dylib hide.m && codesign --force --sign - ../../data/local/hide.dylib
