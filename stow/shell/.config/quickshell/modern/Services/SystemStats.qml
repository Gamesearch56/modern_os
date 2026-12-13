// Shared sensor poller. The only timer that reads /proc and hwmon —
// performance widgets bind here and the timer stops when `watching`
// is false (no consumer visible).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool watching: false
    property real cpuPercent: 0
    property real ramPercent: 0
    property real gpuPercent: 0
    property real cpuTemp: 0
    property real diskPercent: 0
    // Chassis fans often have no tach; amdgpu fan*_input stays 0 here.
    readonly property real tempPercent: Math.min(100, Math.max(0, root.cpuTemp))

    property var _prev: ({ idle: 0, total: 0 })
    property var cpuSamples: []
    property var ramSamples: []
    property var diskSamples: []

    // Temperature: each hwmon file read on its own. Some sensors (DDR5
    // SPD hubs, board chips) answer a read with an error, and awk reading
    // them directly stopped there and printed nothing, so it showed 0 °C.
    Process {
        id: proc
        command: ["sh", "-c", "grep -m1 '^cpu ' /proc/stat; awk '/MemTotal/{t=$2}/MemAvailable/{a=$2} END{print t,a}' /proc/meminfo; df -P -k / | awk 'NR==2{print $2,$3}'; (cat /sys/class/drm/card*/device/gpu_busy_percent /sys/class/drm/card*/gt/gt0/busy_percent 2>/dev/null | head -1; nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null; echo 0) | awk 'NF{print $1; exit}'; for d in /sys/class/hwmon/hwmon*; do n=$(cat \"$d/name\" 2>/dev/null); for f in \"$d\"/temp*_input; do v=$(cat \"$f\" 2>/dev/null) && echo \"$n $v\"; done; done | awk 'BEGIN{best=0;br=99} {r=8; if($1==\"k10temp\"||$1==\"coretemp\"||$1==\"zenpower\")r=0; else if($1==\"cpu_thermal\"||$1==\"acpitz\")r=1; else if($1==\"amdgpu\"||$1==\"nouveau\"||$1==\"i915\")r=3; c=int($2/1000); if(c>0&&c<125&&(r<br||(r==br&&c>best))){best=c;br=r}} END{print best+0}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._parse(this.text)
        }
    }

    Timer {
        interval: Config.widgets.performance?.pollIntervalMs ?? 2000
        running: root.watching
        repeat: true
        onTriggered: proc.running = true
    }

    function _parse(text: string) {
        try {
            const lines = text.trim().split("\n");
            const cpu = (lines[0] ?? "").trim().split(/\s+/);
            if (cpu.length >= 5) {
                const user = Number(cpu[1]) + Number(cpu[2]) + Number(cpu[3]);
                const idle = Number(cpu[4]);
                const total = user + idle;
                const dTotal = total - root._prev.total;
                const dIdle = idle - root._prev.idle;
                if (dTotal > 0)
                    root.cpuPercent = 100 * (1 - dIdle / dTotal);
                root._prev = { idle: idle, total: total };
            }
            const mem = (lines[1] ?? "").trim().split(/\s+/);
            const t = Number(mem[0]);
            const a = Number(mem[1]);
            if (t > 0)
                root.ramPercent = 100 * (1 - a / t);
            const disk = (lines[2] ?? "").trim().split(/\s+/);
            const dt = Number(disk[0]);
            const du = Number(disk[1]);
            if (dt > 0)
                root.diskPercent = 100 * (du / dt);
            const gpu = Number((lines[3] ?? "").trim().split(/\s+/)[0]);
            if (!isNaN(gpu))
                root.gpuPercent = gpu;
            const temp = Number((lines[4] ?? "").trim());
            if (!isNaN(temp))
                root.cpuTemp = temp;
            root.cpuSamples = root._push(root.cpuSamples, root.cpuPercent);
            root.ramSamples = root._push(root.ramSamples, root.ramPercent);
            root.diskSamples = root._push(root.diskSamples, root.diskPercent);
        } catch (e) {
            Logger.warn("SystemStats", String(e));
        }
    }

    function _push(arr: var, v: real): var {
        const next = (arr || []).slice();
        next.push(v);
        if (next.length > 32)
            next.shift();
        return next;
    }
}
