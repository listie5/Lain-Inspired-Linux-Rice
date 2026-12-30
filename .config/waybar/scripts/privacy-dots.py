#!/usr/bin/env python3
"""Show recording activity, excluding speaker playback and screen sharing."""
import html
import json
from pathlib import Path
import subprocess


def pipewire_activity(objects):
    mic, camera = [], []
    for obj in objects:
        if obj.get("type") != "PipeWire:Interface:Node":
            continue
        info = obj.get("info", {})
        props = info.get("props", {})
        if info.get("state") != "running":
            continue
        kind = props.get("media.class", "")
        name = props.get("node.description", props.get("node.name", "Unknown device"))
        # Sink monitor ports and playback nodes are deliberately excluded.
        if kind.startswith("Audio/Source") and not props.get("stream.monitor"):
            mic.append(name)
        if kind == "Video/Source" and (
            props.get("media.role") == "Camera"
            or props.get("device.api") in ("v4l2", "libcamera")
        ):
            camera.append(name)
    return mic, camera


def direct_camera_users():
    """Include camera apps that bypass PipeWire and open V4L2 directly."""
    devices = sorted(Path("/dev").glob("video[0-9]*"))
    if not devices:
        return []
    result = subprocess.run(
        ["fuser", *map(str, devices)], capture_output=True, text=True, timeout=2
    )
    names = set()
    for pid in result.stdout.split():
        if not pid.isdigit():
            continue
        try:
            name = Path(f"/proc/{pid}/comm").read_text().strip()
        except OSError:
            continue
        # These services can hold device handles while the sensor is idle;
        # their actual capture state is read from PipeWire above.
        if name not in {"pipewire", "wireplumber"}:
            names.add(name)
    return sorted(names)


def display(mic, camera):
    dots, tooltip = [], []
    if mic:
        dots.append('<span foreground="#ffad55">●</span>')
        tooltip.append("Microphone active: " + ", ".join(mic))
    if camera:
        dots.append('<span foreground="#69db87">●</span>')
        tooltip.append("Camera active: " + ", ".join(camera))
    return {
        "text": " ".join(dots),
        "tooltip": html.escape("\n".join(tooltip)),
        "class": "active" if dots else "idle",
    }


def main():
    try:
        result = subprocess.run(
            ["pw-dump", "-N"], capture_output=True, text=True, timeout=3, check=True
        )
        mic, camera = pipewire_activity(json.loads(result.stdout))
    except (OSError, subprocess.SubprocessError, ValueError):
        # A failed probe must not silently claim that the sensors are idle.
        print(json.dumps({"text": "?", "tooltip": "Privacy activity monitor unavailable", "class": "error"}))
        return
    try:
        camera.extend(direct_camera_users())
    except (OSError, subprocess.SubprocessError):
        pass
    print(json.dumps(display(mic, sorted(set(camera))), ensure_ascii=False))


if __name__ == "__main__":
    main()
