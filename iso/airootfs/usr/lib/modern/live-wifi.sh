#!/usr/bin/env bash
# Live ISO: hand the radios to NetworkManager and fill the first list of
# networks. Runs beside greetd, not before it: without a network in range
# the retries take over ten seconds, and the installer reaches its Network
# step only after three other pages.
set -euo pipefail

# Wi-Fi in Calamares uses nmcli. The live image keeps NetworkManager on
# wpa_supplicant (the same backend the installed desktop uses). archiso
# enables iwd and a networkd .network for every wlan device. iwd is a
# D-Bus service, so stopping it is not enough: the next lookup starts it
# again and it keeps the radio. networkctl reload does not drop a link
# networkd already configured, so the interface stays out of NM and
# `nmcli device wifi list` prints no names. Mask iwd, release those
# links, then bring them back up: a link left administratively down
# scans as an empty list, which is what Settings does not do after
# install. Leave networkd for wired DHCP so QEMU still has a default
# route without NetworkManager claiming the NIC.
# wl replaces the in-tree driver only for the PCI ids that need it, and
# that new interface has to exist before the down/up pass below.
/usr/lib/modern/live-wifi-wl.sh || true
rm -f /etc/systemd/network/20-wlan.network /etc/systemd/network/20-wwan.network
if [ -d /sys/class/net ]; then
    for nic in /sys/class/net/*; do
        [ -d "$nic/wireless" ] || [ -d "$nic/phy80211" ] || continue
        name="${nic##*/}"
        networkctl down "$name" 2>/dev/null || true
        ip link set "$name" down 2>/dev/null || true
    done
fi
networkctl reload 2>/dev/null || true
systemctl mask --now iwd.service 2>/dev/null || true
rfkill unblock wifi 2>/dev/null || true
systemctl enable --now NetworkManager.service
# networkctl down clears IFF_UP; live-wifi-up.sh brings it back and
# records why a list stays empty. The radio can appear after firmware
# loads, and one early empty scan is what the installer would show, so
# retry here. The Network step scans by itself too, and Refresh there runs
# the same script again.
for _ in 1 2 3 4 5; do
    /usr/lib/modern/live-wifi-up.sh --scan >/dev/null 2>&1 || true
    if nmcli -t -f SSID device wifi list 2>/dev/null | grep -q .; then
        break
    fi
    sleep 2
done

# QEMU has no 802.11 device. iso-qemu.sh --wifi-sim sets this fw_cfg and
# omits the virtio NIC so the Network step shows Wi-Fi instead of Ethernet.
if [ -r /sys/firmware/qemu_fw_cfg/by_name/opt/org.modernos/wifi-sim/raw ]; then
    /usr/lib/modern/live-wifi-sim.sh || true
fi
