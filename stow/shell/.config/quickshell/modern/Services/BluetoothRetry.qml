pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// The second try of a connect that dropped back to Disconnected. A headset
// taken out of its case connects back by itself, and that collides with
// ours (BlueZ: br-connection-create-socket). After a short pause the link
// is often up already; otherwise connect once more. A link that comes up
// after BluetoothLink gave up clears its error (late).
Singleton {
    id: root

    readonly property bool waiting: pause.running
    property bool _used: false

    // One retry per connect: true when it starts, false when it was used.
    function take(): bool {
        if (root._used)
            return false;
        root._used = true;
        pause.restart();
        return true;
    }
    function stop() {
        root._used = false;
        pause.stop();
    }
    function late() {
        const addr = BluetoothLink.errorAddress;
        const d = !BluetoothLink.busy && addr.length ? BluetoothLink._device(addr) : null;
        if (d && BluetoothAudio.linked(d))
            BluetoothLink._late(addr);
    }

    Timer {
        id: pause
        interval: Math.max(Motion.bluetoothRetryMs, 1)
        onTriggered: root._again()
    }

    function _again() {
        const d = BluetoothLink._device(BluetoothLink.pendingAddress);
        if (!d)
            return BluetoothLink._fail();
        if (BluetoothAudio.linked(d))
            return BluetoothLink._ok();
        try {
            BluetoothLink.link(d);
        } catch (e) {
            Logger.warn("Bluetooth", String(e));
            return BluetoothLink._fail();
        }
        BluetoothLink.restartTimeout();
    }
}
