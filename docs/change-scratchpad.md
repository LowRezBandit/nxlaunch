header gradient missing so hard cut off of content scrolling upward

get game folder location from NXNative Builder if installed

complete sound function mapping:

Sound (minimal) │ Function / Trigger │ Location
─────────────────────────┼─────────────────────────────────────────────────────────────────────────────────────────┼───────────────────────────────
select.mp3 │ applyNewSelection(_:) — moving selection (D-pad, stick, arrows, Page Up/Down, Home/End) │ src/LauncherView.swift:694
blocked.mp3 │ applyNewSelection(_:) — hitting grid bounds (no-op move) │ src/LauncherView.swift:690
toggle-on.mp3 │ Toggling sort mode (Recent / A–Z / Z–A) via shoulder button or Tab │ src/AppDelegate.swift:124
snap.mp3 │ toggleGridLayout() — cycling 5×4 / 4×3 / 3×2 via Select or G │ src/AppDelegate.swift:259
complete.mp3 │ rescanGames(playFeedback: true) — manual rescan via X or R │ src/AppDelegate.swift:253
start.mp3 │ launchSelected(fullscreenDirect:) — launching a game (A/Return or Y/S) │ src/AppDelegate.swift:267
error.mp3 │ gameLauncher.onLaunchFailed — game failed to launch │ src/AppDelegate.swift:204
wake.mp3 │ gameLauncher.onGameExited — returning to launcher after game exits │ src/AppDelegate.swift:194
open.mp3 │ setQuitPrompt(true) — opening quit prompt (B / Esc) │ src/AppDelegate.swift:212
close.mp3 │ setQuitPrompt(false) — cancelling quit prompt (B / Esc) │ src/AppDelegate.swift:212
stop.mp3 │ Confirming quit in quit prompt (A / Return) │ src/AppDelegate.swift:104
connect.mp3 │ controllerConnected(_:) — controller connects while launcher is active │ src/ControllerInput.swift:137
disconnect.mp3 │ controllerDisconnected(_:) — controller disconnects while launcher is active │ src/ControllerInput.swift:146
