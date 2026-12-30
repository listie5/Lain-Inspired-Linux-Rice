#!/usr/bin/env python3
"""Render only players with a track title, and control the displayed player."""
import argparse
import html
import json


def render_track(title, artist, name, status):
    title, artist = title.strip(), artist.strip()
    if not title:
        return {"text": "", "tooltip": "", "class": "empty"}
    icons = {"spotify": "", "firefox": "", "chromium": "", "brave": "", "Lollypop": "", "kdeconnect": ""}
    icon = "" if status == "Paused" else icons.get(name.split(".")[0], "")
    text = title + (" - " + artist if artist else "")
    if len(text) > 38:
        text = text[:37] + "…"
    return {
        "text": html.escape(icon + " " + text),
        "tooltip": html.escape(f"{title}" + (f"\n{artist}" if artist else "") + f"\n{name} · {status}"),
        "class": [name.split(".")[0], status.lower()],
    }


def select_player():
    import gi
    gi.require_version("Playerctl", "2.0")
    from gi.repository import Playerctl
    candidates = []
    for name in Playerctl.list_players():
        try:
            player = Playerctl.Player.new_from_name(name)
            title = player.get_title() or ""
            if not title.strip():
                continue
            try:
                artist = player.get_artist() or ""
            except Exception:
                artist = ""
            status = player.props.playback_status.value_nick.capitalize()
            priority = {"Playing": 0, "Paused": 1, "Stopped": 2}.get(status, 3)
            candidates.append((priority, player, title, artist, player.props.player_name, status))
        except Exception:
            # A disappearing or incomplete player must not create an empty pill.
            continue
    return min(candidates, key=lambda row: row[0]) if candidates else None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--action", choices=("play-pause", "previous", "next"))
    args = parser.parse_args()
    try:
        selected = select_player()
        if args.action:
            if selected:
                getattr(selected[1], args.action.replace("-", "_"))()
            return
        output = render_track(*selected[2:]) if selected else render_track("", "", "", "")
    except Exception:
        output = render_track("", "", "", "")
    print(json.dumps(output, ensure_ascii=False))


if __name__ == "__main__":
    main()
