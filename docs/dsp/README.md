# Agent Looper browser effects

WindowsDSP.hpp is the unmodified built-in stereo FX engine from Agent Looper for Mac 1.9.3 (Source/Native), adapted from the Windows app. See LICENSE.txt and POTS.LICENSE.txt. Web.cpp exposes the engine to the AudioWorklet in ../preview.js. Alloc.cpp supplies single-threaded allocation for the browser build. The host runs at 48 kHz and mixes dry audio and wet returns with its own output guard. Browser-only example plug-ins switch the whole rack to the JS preview.

## Rebuild from this directory with Zig 0.13.0

    zig c++ -target wasm32-wasi -std=c++17 -O3 -DNDEBUG -fno-exceptions -fno-rtti -c Web.cpp -o Web.o
    zig c++ -target wasm32-wasi -std=c++17 -O3 -fno-exceptions -fno-rtti -c Alloc.cpp -o Alloc.o
    zig cc -target wasm32-wasi -mexec-model=reactor -O3 -Wl,--export=init -Wl,--export=render -Wl,--export=parameter Web.o Alloc.o -o agent.wasm

Copy agent.wasm to the parent directory for deployment. Run the optional comparison in a scratch copy of this directory, keeping the generated binary next to compare.cjs.

    zig c++ -std=c++17 -O2 -DNDEBUG -fno-exceptions -fno-rtti check.cpp -o check.exe
    ./check.exe
    node compare.cjs

The native check writes reference.bin. The comparison prints elapsed milliseconds per second of audio, peak amplitude, maximum error and RMS error. This measures the FX engine in isolation.
