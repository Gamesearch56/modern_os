// The only place duration/easing/spring numbers exist — see
// docs/MOTION.md for the full motion system this implements and the
// Hyprland-side mirror (stow/hypr/.config/hypr/modules/motion_tokens.lua
// + modules/animations.lua). Nothing else in the codebase should contain
// a literal millisecond value or bezier curve; scripts/lint-layers.sh
// greps for that and fails the build on a hit.
pragma Singleton

import Quickshell

Singleton {
    id: root

    // Raw MD3 control points, kept in sync BY HAND with
    // modules/motion_tokens.lua's `bezier` table (a build step was judged
    // more complexity than the drift risk, since these change rarely —
    // see docs/DECISIONS.md). Verified against the Material 3 motion
    // spec during development.
    readonly property var curveEmphasized: [0.2, 0.0, 0.0, 1.0]
    readonly property var curveEmphasizedDecelerate: [0.05, 0.7, 0.1, 1.0]
    readonly property var curveEmphasizedAccelerate: [0.3, 0.0, 0.8, 0.15]
    readonly property var curveStandard: [0.2, 0.0, 0.0, 1.0]

    // Ready to assign directly to `easing.bezierCurve` — QML's
    // BezierSpline format is [cx1, cy1, cx2, cy2, endX, endY, ...] and
    // must end at (1, 1); modules/motion_tokens.lua only needs the 4 raw
    // control-point numbers above, which is why they're kept separate.
    readonly property var easingEmphasized: curveEmphasized.concat([1.0, 1.0])
    readonly property var easingEmphasizedDecelerate: curveEmphasizedDecelerate.concat([1.0, 1.0])
    readonly property var easingEmphasizedAccelerate: curveEmphasizedAccelerate.concat([1.0, 1.0])
    readonly property var easingStandard: curveStandard.concat([1.0, 1.0])

    readonly property int durationShort: 100
    readonly property int durationMedium: 250
    readonly property int durationLong: 400
    readonly property int durationExtraLong: 600
    // Resting the pointer on a cut-off file name this long shows it in
    // full. Wall clock: it is about reading, not animation speed.
    readonly property int durationNameTip: 500
    readonly property int durationConfigWrite: 200
    // Store load-more footer — wall clock so the bar is readable.
    readonly property int durationStorePage: 1000
    // Wall-clock hide for recording chrome — not MD3 motion, never scaled.
    readonly property int durationRecordingChrome: 3000
    // Imageviewer and Mediaplayer controls hide after the pointer rests
    // this long — wall clock.
    readonly property int durationViewerChromeIdle: 3000
    // A Mediaplayer volume/speed/seek message stays up to read — wall clock.
    readonly property int durationPlayerOsd: 1200
    // Unscaled: how often the timeline preview may seek while the pointer moves.
    readonly property int durationSeekPreview: 60
    // NetworkManager wifi rescan — not MD3 motion, never scaled.
    readonly property int durationWifiScan: 8000
    // BlueZ inquiry restart — not MD3 motion, never scaled.
    readonly property int durationBluetoothScan: 8000
    // Paging a multipoint headset while the other host answers. Wall clock.
    readonly property int durationBluetoothConnect: 15000
    // Confirm-on-device pairing. Wall clock, not MD3 motion.
    readonly property int durationBluetoothPair: 30000
    // Pause before the one retry of a connect that dropped (BluetoothRetry):
    // time for a headset that connected back by itself to show its link.
    readonly property int durationBluetoothRetry: 1500
    // One classic inquiry window (about 5 s) before pairing a headset, so
    // BlueZ pairs over BR/EDR. Wall clock, not MD3 motion.
    readonly property int durationBluetoothClassicScan: 6000
    // BlueZ merges every client's discovery filter, so the classic scan
    // waits until the shell's own search has stopped: a short quiet spell
    // for a Start still in flight, and a cap for a Stop that never answers.
    readonly property int durationBluetoothQuiet: 300
    readonly property int durationBluetoothStopWait: 3000
    // A user Connect on a link without audio waits past BlueZ's own A2DP
    // fallback (about 3 s after the link), so the two never cross. Wall clock.
    readonly property int durationBluetoothProfile: 4000
    // Silence fed to a headset that just reconnected, longer than the
    // window in which buds queue audio and play it late; with the suspend
    // that follows, audio moves over about 3 s after the reconnect. Wall clock.
    readonly property int durationBluetoothWarm: 1000
    // 100% stays up long enough to read, then the shell restarts.
    readonly property int durationUpdateSettle: 400
    // Night light schedule check.
    readonly property int durationScheduleTick: 30000
    // Alt+Tab: how long Alt is held before the Overview shows.
    readonly property int durationSwitcherReveal: 160
    // After the link is up, before the one login update check. Wall clock.
    readonly property int durationBootSettle: 12000
    // The first-run tour starts this long after the shell is up: the bar
    // and the dock have mapped by then.
    readonly property int durationTourStart: 1500
    // Boot and opening the update page share one search. A second automatic
    // search inside this gap is skipped; the search button ignores it.
    readonly property int durationUpdateCheckGap: 300000
    // Re-read of a file another process is still rewriting — never scaled.
    readonly property int durationFileSettle: 400
    // Overlays fade out before a problem report's screenshots — wall clock.
    readonly property int durationReportCapture: 350
    // External process watchdog (ddcutil / hyprctl / theme-apply) — wall clock.
    readonly property int durationProcessWatch: 20000
    readonly property int durationFollowWatch: 30000
    // How long a launch waits for a running single-instance app to ask
    // its window to activate (Steam can take several seconds).
    readonly property int durationLaunchFocus: 8000
    // A program still opening after this is "taking longer"; after the
    // second the launch indicator and the busy cursor give up on it.
    readonly property int durationLaunchSlow: 12000
    readonly property int durationLaunchGiveUp: 45000
    // The tour opens sample windows, then the Overview on them.
    readonly property int durationTourSamples: 1200
    // After a start, how long more windows of that program (Steam's login,
    // then its library) still open on the workspace it was started on.
    readonly property int durationLaunchHome: 30000
    // MD3 indeterminate circular progress: one turn, one arc grow/shrink.
    // Wall clock: a spinner that slows down reads as a stall.
    readonly property int durationSpinnerTurn: 1568
    readonly property int durationSpinnerSweep: 1333
    // One half of a dock bounce (up or down) while a program opens.
    readonly property int durationDockHop: 360

    readonly property real scale: Config.motion.scale ?? 1.0 // 0 = off (accessibility/slow machine), 1.5 = slow-mo for demos
    readonly property string overlay: Config.motion.overlay ?? "fadeZoom"

    // Bindable scaled durations — `duration: Motion.short()` does not
    // re-evaluate when scale changes; `Motion.shortMs` does.
    readonly property int shortMs: Math.round(durationShort * root.scale)
    readonly property int mediumMs: Math.round(durationMedium * root.scale)
    readonly property int longMs: Math.round(durationLong * root.scale)
    readonly property int extraLongMs: Math.round(durationExtraLong * root.scale)
    readonly property int configWriteMs: Math.round(durationConfigWrite * (root.scale === 0 ? 1 : root.scale))
    readonly property int storePageMs: root.durationStorePage
    readonly property int recordingChromeMs: root.durationRecordingChrome
    readonly property int viewerChromeIdleMs: root.durationViewerChromeIdle
    readonly property int playerOsdMs: root.durationPlayerOsd
    readonly property int seekPreviewMs: root.durationSeekPreview
    readonly property int wifiScanMs: root.durationWifiScan
    readonly property int bluetoothScanMs: root.durationBluetoothScan
    readonly property int bluetoothConnectMs: root.durationBluetoothConnect
    readonly property int bluetoothPairMs: root.durationBluetoothPair
    readonly property int bluetoothRetryMs: root.durationBluetoothRetry
    readonly property int bluetoothClassicScanMs: root.durationBluetoothClassicScan
    readonly property int bluetoothQuietMs: root.durationBluetoothQuiet
    readonly property int bluetoothStopWaitMs: root.durationBluetoothStopWait
    readonly property int bluetoothProfileMs: root.durationBluetoothProfile
    readonly property int bluetoothWarmMs: root.durationBluetoothWarm
    readonly property int updateSettleMs: root.durationUpdateSettle
    readonly property int scheduleTickMs: root.durationScheduleTick
    readonly property int switcherRevealMs: root.durationSwitcherReveal
    readonly property int bootSettleMs: root.durationBootSettle
    readonly property int tourStartMs: root.durationTourStart
    readonly property int updateCheckGapMs: root.durationUpdateCheckGap
    readonly property int fileSettleMs: root.durationFileSettle
    readonly property int processWatchMs: root.durationProcessWatch
    readonly property int reportCaptureMs: root.durationReportCapture
    readonly property int followWatchMs: root.durationFollowWatch
    readonly property int launchFocusMs: root.durationLaunchFocus
    readonly property int tourSamplesMs: root.durationTourSamples
    readonly property int launchSlowMs: root.durationLaunchSlow
    readonly property int launchGiveUpMs: root.durationLaunchGiveUp
    readonly property int launchHomeMs: root.durationLaunchHome
    readonly property int spinnerTurnMs: root.durationSpinnerTurn
    readonly property int spinnerSweepMs: root.durationSpinnerSweep
    readonly property int dockHopMs: Math.round(durationDockHop * root.scale)
    readonly property bool overlaysFade: root.scale !== 0 && root.overlay !== "zoom"
    readonly property bool overlaysZoom: root.scale !== 0 && root.overlay !== "fade"

    // Always read duration through these, never the raw duration*
    // properties directly, so `config.json`'s motion.scale always applies.
    function short(): int { return root.shortMs; }
    function medium(): int { return root.mediumMs; }
    function long(): int { return root.longMs; }
    function extraLong(): int { return root.extraLongMs; }

    // Overlay enter/exit — Modules/Widgets call these instead of
    // branching on motion.overlay. scale 0 is instant (opacity stays
    // 1 while open; the loader unmounts on close).
    function overlayOpacity(open: bool): real {
        return open ? 1 : 0;
    }

    function overlayScale(open: bool): real {
        if (root.scale === 0 || root.overlay === "fade")
            return 1;
        return open ? 1 : 0.92;
    }

    // Inverse of the closed overlay scale (~0.92 → ~1.087). Search
    // fields use this as a focused bump so motion.overlay still owns
    // the number; fade-only / scale-0 stays at 1.
    function overlayFocusScale(): real {
        const closed = root.overlayScale(false);
        return closed > 0 ? 1 / closed : 1;
    }

    // Named SpringAnimation presets — real QML SpringAnimation property
    // names are `spring` (stiffness) and `damping` (0-1, lower = faster
    // settle), not the stiffness/tension naming other motion libraries
    // use. Starting points, not final — tune by eye once the shell
    // actually renders on screen. Usage:
    //   Behavior on scale { SpringAnimation { spring: Motion.springSnappy.spring; damping: Motion.springSnappy.damping } }
    // Dock icon hover and the press that runs before a pin opens.
    // Kept here so a fade-only overlay does not flatten the dock zoom.
    readonly property real dockPop: 1.12
    readonly property real dockPress: 0.92
    // An opening program: the pin grows a little, hops by this share of
    // the icon size, and pops once (dockLand) when its window is there.
    readonly property real dockLaunchGrow: 1.08
    readonly property real dockHop: 0.28
    readonly property real dockLand: 1.18
    readonly property var springSnappy: ({ spring: 3.5, damping: 0.4 })
    readonly property var springGentle: ({ spring: 2.2, damping: 0.5 })
    readonly property var springBouncy: ({ spring: 4.0, damping: 0.25 })
}
