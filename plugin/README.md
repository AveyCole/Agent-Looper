# Agent Looper plug-in preview

Insert Agent Looper as an audio effect on a mono or stereo track. Enable track monitoring for a live instrument. Record starts an empty bank and Finish closes the loop. Dub adds to that loop. Clear discards it. Use the input dial to adjust dry monitoring. Each bank holds up to 60 seconds. Click Settings to switch between Studio and Blueprint.

Session recall includes both stereo tapes, playback positions, direction, input channel mode, levels and theme. A saved recording or overdub reopens in playback. The host must support the resulting session size. This version runs freely and does not include standalone effects, layer editing, clock sync or project import.

Extract the ZIP. Copy the whole .vst3 bundle to Common Files/VST3 under Program Files on Windows or ~/Library/Audio/Plug-Ins/VST3 on Apple Silicon Mac. For Logic, copy the .component bundle to ~/Library/Audio/Plug-Ins/Components. Restart the host and rescan. The Mac builds are ad hoc signed and have not been notarized.

Build with CMake using the commands in .github/workflows/plugins.yml. JUCE 8.0.8 is fetched at configure time. The plugin is distributed under AGPL-3.0, see https://www.gnu.org/licenses/agpl-3.0.html.
