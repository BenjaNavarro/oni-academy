#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
(cd "$build" && "${GODOT:-godot}" --headless --dump-gdextension-interface --quit)
mkdir -p bin
"${CXX:-c++}" -std=c++17 -O3 -Wall -Wextra -fno-exceptions -fno-rtti -fvisibility=hidden \
    -shared -fPIC -I"$build" extension.cpp -o "$build/liboni_motion.so"
mv "$build/liboni_motion.so" bin/

# Opcional en Linux con Clang + LLD. La DLL solo utiliza la API de Godot.
if [[ ${1:-} == --windows ]]; then
    printf '#include <stddef.h>\n' > "$build/cstddef"
    printf '#include <stdint.h>\n' > "$build/cstdint"
    printf 'extern "C" { int _fltused = 0; }\n#include "extension.cpp"\n' > "$build/win.cpp"
    clang++ --target=x86_64-pc-windows-msvc -std=c++17 -ffreestanding -fno-rtti -fno-exceptions \
        -fno-stack-protector -O3 -I"$build" -I. -c "$build/win.cpp" -o "$build/oni.obj"
    lld-link /dll /noentry /nodefaultlib /out:"$build/oni_motion.dll" "$build/oni.obj"
    mv "$build/oni_motion.dll" bin/
fi
