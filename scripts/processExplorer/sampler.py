#!/usr/bin/env python3
"""Stream system and process samples for the Process Explorer panel.

    sampler.py INTERVAL_MS

Prints one JSON object per line every INTERVAL_MS. Rates (CPU %, disk and
network throughput, power) are deltas between consecutive samples, so the
script primes itself once before the first line. Reads only /proc and /sys;
it never needs root.
"""

import glob
import json
import os
import pwd
import socket
import struct
import sys
import time

CLK_TCK = os.sysconf("SC_CLK_TCK")
PAGE_SIZE = os.sysconf("SC_PAGE_SIZE")
REAL_FS = {"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "vfat", "exfat", "ntfs", "ntfs3", "zfs", "bcachefs"}
MAX_DISKS = 4


def read(path, default=""):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return default


def read_int(path, default=None):
    try:
        return int(read(path).strip())
    except ValueError:
        return default


_users = {}


def user_name(uid):
    if uid not in _users:
        try:
            _users[uid] = pwd.getpwuid(uid).pw_name
        except KeyError:
            _users[uid] = str(uid)
    return _users[uid]


def cpu_info():
    text = read("/proc/cpuinfo")
    model = ""
    cores = set()
    threads = 0
    physical = "0"
    for line in text.splitlines():
        key, _, value = line.partition(":")
        key = key.strip()
        value = value.strip()
        if key == "processor":
            threads += 1
        elif key == "model name" and not model:
            model = value
        elif key == "physical id":
            physical = value
        elif key == "core id":
            cores.add((physical, value))
    for noise in ("(R)", "(TM)", "(tm)", " CPU", " Processor"):
        model = model.replace(noise, "")
    # "AMD Ryzen 7 7840U w/ Radeon 780M Graphics" -> "AMD Ryzen 7 7840U"
    model = model.split(" w/ ")[0].split(" with ")[0]
    model = " ".join(model.split())
    return {"model": model, "cores": len(cores) or threads, "threads": threads}


def cpu_times():
    """Per-line (total, idle) jiffies from /proc/stat, plus the raw text."""
    result = []
    text = read("/proc/stat")
    for line in text.splitlines():
        if not line.startswith("cpu"):
            break
        parts = line.split()
        values = [int(v) for v in parts[1:9]]
        idle = values[3] + values[4]
        result.append((sum(values), idle))
    return result, text


def stat_field(text, name):
    for line in text.splitlines():
        if line.startswith(name + " "):
            return int(line.split()[1])
    return 0


def cpu_freq_ghz():
    values = []
    for path in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq"):
        value = read_int(path)
        if value:
            values.append(value)
    return (sum(values) / len(values) / 1e6) if values else None


def find_temp_sensor():
    preferred = ("k10temp", "zenpower", "coretemp", "cpu_thermal", "acpitz")
    found = {}
    for hwmon in glob.glob("/sys/class/hwmon/hwmon*"):
        name = read(os.path.join(hwmon, "name")).strip()
        if name in preferred and name not in found:
            inputs = sorted(glob.glob(os.path.join(hwmon, "temp*_input")))
            if not inputs:
                continue
            chosen = inputs[0]
            for path in inputs:
                label = read(path.replace("_input", "_label")).strip()
                if label in ("Tctl", "Tdie", "Package id 0"):
                    chosen = path
                    break
            found[name] = chosen
    for name in preferred:
        if name in found:
            return found[name]
    zones = glob.glob("/sys/class/thermal/thermal_zone*/temp")
    return zones[0] if zones else None


def find_energy_source():
    """A cumulative energy counter (µJ) or, failing that, a battery power reading (µW)."""
    for path in glob.glob("/sys/class/powercap/*/energy_uj"):
        name = read(os.path.join(os.path.dirname(path), "name")).strip()
        if name.startswith("package") and os.access(path, os.R_OK) and read_int(path) is not None:
            return ("energy", path)
    for supply in glob.glob("/sys/class/power_supply/*"):
        if read(os.path.join(supply, "type")).strip() != "Battery":
            continue
        if os.path.exists(os.path.join(supply, "power_now")):
            return ("battery", supply)
    return (None, None)


def memory():
    info = {}
    for line in read("/proc/meminfo").splitlines():
        key, _, rest = line.partition(":")
        try:
            info[key] = int(rest.split()[0]) * 1024
        except (IndexError, ValueError):
            pass
    total = info.get("MemTotal", 0)
    available = info.get("MemAvailable", 0)
    free = info.get("MemFree", 0)
    cached = info.get("Cached", 0) + info.get("Buffers", 0) + info.get("SReclaimable", 0) - info.get("Shmem", 0)
    return {
        "total": total,
        "used": max(0, total - available),
        "cached": max(0, cached),
        "available": available,
        "free": free,
        "swapTotal": info.get("SwapTotal", 0),
        "swapUsed": max(0, info.get("SwapTotal", 0) - info.get("SwapFree", 0)),
    }


def disks():
    seen = set()
    result = []
    for line in read("/proc/mounts").splitlines():
        parts = line.split()
        if len(parts) < 3 or parts[2] not in REAL_FS:
            continue
        device, mount = parts[0], parts[1].replace("\\040", " ")
        if device in seen or mount.startswith(("/boot", "/efi", "/snap", "/var/lib")):
            continue
        try:
            stat = os.statvfs(mount)
        except OSError:
            continue
        seen.add(device)
        total = stat.f_blocks * stat.f_frsize
        if total <= 0:
            continue
        free = stat.f_bavail * stat.f_frsize
        result.append({"mount": mount, "total": total, "used": total - free})
    result.sort(key=lambda d: (d["mount"] != "/", d["mount"] != "/home", d["mount"]))
    return result[:MAX_DISKS]


def disk_sectors():
    read_total = write_total = 0
    for line in read("/proc/diskstats").splitlines():
        parts = line.split()
        if len(parts) < 10:
            continue
        name = parts[2]
        if name.startswith(("loop", "ram", "zram", "dm-", "sr", "md")):
            continue
        if not os.path.exists(f"/sys/block/{name}"):
            continue  # a partition; its whole disk is counted already
        read_total += int(parts[5])
        write_total += int(parts[9])
    return read_total * 512, write_total * 512


def default_interface():
    for line in read("/proc/net/route").splitlines()[1:]:
        parts = line.split()
        if len(parts) > 3 and parts[1] == "00000000" and int(parts[3], 16) & 2:
            return parts[0]
    for path in sorted(glob.glob("/sys/class/net/*")):
        name = os.path.basename(path)
        if name != "lo" and read(os.path.join(path, "operstate")).strip() == "up":
            return name
    return ""


def interface_address(name):
    if not name:
        return ""
    try:
        import fcntl

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            packed = fcntl.ioctl(sock.fileno(), 0x8915, struct.pack("256s", name[:15].encode()))
            return socket.inet_ntoa(packed[20:24])
    except OSError:
        return ""


def net_bytes(name):
    if not name:
        return 0, 0
    base = f"/sys/class/net/{name}/statistics"
    return read_int(f"{base}/rx_bytes", 0), read_int(f"{base}/tx_bytes", 0)


def processes(boot_time):
    result = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        text = read(f"/proc/{pid}/stat")
        if not text:
            continue
        open_paren, close_paren = text.find("("), text.rfind(")")
        comm = text[open_paren + 1:close_paren]
        fields = text[close_paren + 2:].split()
        if len(fields) < 22:
            continue
        ppid = int(fields[1])
        if pid == 2 or ppid == 2:
            continue  # kernel threads
        try:
            uid = os.stat(f"/proc/{pid}").st_uid
        except OSError:
            continue
        cmdline = read(f"/proc/{pid}/cmdline").replace("\0", " ").strip()
        name = comm
        if cmdline and len(comm) == 15:
            # comm is cut at 15 characters; recover the full name from argv[0].
            first = os.path.basename(cmdline.split(" ")[0])
            if first.startswith(comm):
                name = first
        result[pid] = {
            "pid": pid,
            "ppid": ppid,
            "name": name,
            "user": user_name(uid),
            "uid": uid,
            "state": fields[0],
            "ticks": int(fields[11]) + int(fields[12]),
            "nice": int(fields[16]),
            "threads": int(fields[17]),
            "start": boot_time + int(fields[19]) / CLK_TCK,
            "mem": int(fields[21]) * PAGE_SIZE,
            "cmd": cmdline or f"[{comm}]",
        }
    return result


def format_start(timestamp, now):
    started = time.localtime(timestamp)
    today = time.localtime(now)
    if (started.tm_year, started.tm_yday) == (today.tm_year, today.tm_yday):
        return time.strftime("%H:%M", started)
    return time.strftime("%b %d", started).replace(" 0", " ")


def main():
    interval = max(0.2, (int(sys.argv[1]) if len(sys.argv) > 1 else 1000) / 1000)
    info = cpu_info()
    temp_path = find_temp_sensor()
    energy_kind, energy_path = find_energy_source()
    host = socket.gethostname()
    me = pwd.getpwuid(os.getuid()).pw_name

    times, stat_text = cpu_times()
    boot_time = stat_field(stat_text, "btime")
    procs = processes(boot_time)
    disk_prev = disk_sectors()
    iface = default_interface()
    net_prev = net_bytes(iface)
    energy_prev = read_int(energy_path) if energy_kind == "energy" else None
    last = time.monotonic()

    while True:
        time.sleep(interval)
        now_mono = time.monotonic()
        elapsed = max(1e-3, now_mono - last)
        last = now_mono
        now = time.time()

        new_times, stat_text = cpu_times()
        usage = []
        for (total, idle), (prev_total, prev_idle) in zip(new_times, times):
            delta = total - prev_total
            usage.append(0.0 if delta <= 0 else max(0.0, min(100.0, 100.0 * (1 - (idle - prev_idle) / delta))))
        times = new_times

        new_procs = processes(boot_time)
        rows = []
        running = threads = 0
        for pid, proc in new_procs.items():
            prev = procs.get(pid)
            delta = proc["ticks"] - prev["ticks"] if prev and prev["start"] == proc["start"] else 0
            cpu = max(0.0, 100.0 * delta / CLK_TCK / elapsed)
            if proc["state"] == "R":
                running += 1
            threads += proc["threads"]
            rows.append({
                "pid": pid,
                "ppid": proc["ppid"],
                "name": proc["name"],
                "user": proc["user"],
                "mine": proc["user"] == me,
                "state": proc["state"],
                "cpu": round(cpu, 1),
                "mem": proc["mem"],
                "thr": proc["threads"],
                "nice": proc["nice"],
                "start": format_start(proc["start"], now),
                "cmd": proc["cmd"][:400],
            })
        procs = new_procs

        disk_now = disk_sectors()
        disk_rate = [(disk_now[i] - disk_prev[i]) / elapsed for i in (0, 1)]
        disk_prev = disk_now

        current_iface = default_interface()
        if current_iface != iface:
            iface = current_iface
            net_prev = net_bytes(iface)
        net_now = net_bytes(iface)
        net_rate = [max(0, net_now[i] - net_prev[i]) / elapsed for i in (0, 1)]
        net_prev = net_now

        watts = None
        if energy_kind == "energy":
            energy_now = read_int(energy_path)
            if energy_now is not None and energy_prev is not None and energy_now >= energy_prev:
                watts = (energy_now - energy_prev) / 1e6 / elapsed
            energy_prev = energy_now
        elif energy_kind == "battery":
            status = read(os.path.join(energy_path, "status")).strip()
            power = read_int(os.path.join(energy_path, "power_now"))
            if power and status == "Discharging":
                watts = power / 1e6

        temp = read_int(temp_path) if temp_path else None
        uptime = float(read("/proc/uptime", "0 0").split()[0])
        load = read("/proc/loadavg", "0 0 0").split()[:3]

        sample = {
            "host": host,
            "user": me,
            "uptime": uptime,
            "load": [float(v) for v in load],
            "cpu": {
                "model": info["model"],
                "cores": info["cores"],
                "threads": info["threads"],
                "total": usage[0] if usage else 0,
                "perCore": usage[1:],
                "freq": cpu_freq_ghz(),
                "temp": temp / 1000 if temp is not None else None,
            },
            "power": watts,
            "memory": memory(),
            "disks": disks(),
            "diskRead": disk_rate[0],
            "diskWrite": disk_rate[1],
            "net": {
                "iface": iface,
                "address": interface_address(iface),
                "down": net_rate[0],
                "up": net_rate[1],
                "downTotal": net_now[0],
                "upTotal": net_now[1],
            },
            "tasks": len(rows),
            "running": running,
            "threads": threads,
            "processes": rows,
        }
        try:
            sys.stdout.write(json.dumps(sample, separators=(",", ":")) + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            return


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
