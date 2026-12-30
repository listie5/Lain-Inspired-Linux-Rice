#!/usr/bin/env python3
"""Hover calendar for the rightmost Waybar clock (GTK layer-shell)."""
import calendar
import datetime as dt
import json
from pathlib import Path
import subprocess
import time
import gi

gi.require_version('Gtk', '3.0')
gi.require_version('GtkLayerShell', '0.1')
from gi.repository import Gtk, Gdk, GLib, GtkLayerShell, Pango

ROOT = Path.home() / '.config/waybar'

def today():
    return dt.date.today()

def shift_month(year, month, delta):
    value = year * 12 + month - 1 + delta
    year, month = divmod(value, 12)
    return max(1, min(9999, year)), month + 1

class CalendarPopup:
    def __init__(self):
        self.win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.win.set_name('hover-calendar')
        self.win.set_resizable(False)
        GtkLayerShell.init_for_window(self.win)
        GtkLayerShell.set_namespace(self.win, 'waybar-calendar')
        GtkLayerShell.set_layer(self.win, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_keyboard_mode(self.win, GtkLayerShell.KeyboardMode.NONE)
        GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.RIGHT, True)
        GtkLayerShell.set_exclusive_zone(self.win, 0)
        css = Gtk.CssProvider()
        css.load_from_data(b'''
#hover-calendar { background: #121618; color: #e3e1e9; border: 1px solid #555968; border-radius: 9px; }
#hover-calendar * { font-family: "Space Mono"; font-size: 13px; }
#hover-calendar button { background: transparent; color: #e3e1e9; border: none; box-shadow: none; padding: 2px 6px; min-height: 20px; min-width: 20px; }
#hover-calendar button:hover { background: #363b4c; border-radius: 4px; }
#hover-calendar label { padding: 2px; }
#hover-calendar .today { background: #ffe8ac; color: #111827; font-weight: bold; text-decoration: underline; border-radius: 3px; }
#hover-calendar .weekday { color: #b7c4ff; }
''')
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        box.set_border_width(8)
        self.win.add(box)
        header = Gtk.Box(spacing=2)
        box.pack_start(header, False, False, 0)
        for text, delta in [('‹', -1), ('', 0), ('›', 1)]:
            if not delta:
                self.title = Gtk.Label()
                header.pack_start(self.title, True, True, 0)
            else:
                button = Gtk.Button(label=text)
                button.set_tooltip_text('Previous month (Shift: previous year)' if delta < 0 else 'Next month (Shift: next year)')
                button.connect('button-press-event', self.navigate, delta)
                header.pack_start(button, False, False, 0)
        self.grid = Gtk.Grid(column_spacing=2, row_spacing=1)
        box.pack_start(self.grid, False, False, 0)
        self.visible = False
        self.last_inside = 0
        self.hover_since = None
        self.monitors = []
        self.monitor_refresh = 0
        # Match the clock's font and horizontal padding in style.css.
        self.measure = Gtk.Label()
        self.measure.override_font(Pango.FontDescription('Space Mono 13px'))
        GLib.timeout_add(150, self.poll)

    def render(self):
        for child in self.grid.get_children():
            self.grid.remove(child)
        self.title.set_text(f'{calendar.month_name[self.month]} {self.year}')
        # Preserve the existing calendar's Sunday-first layout.
        for col, name in enumerate(['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa']):
            label = Gtk.Label(label=name)
            label.get_style_context().add_class('weekday')
            self.grid.attach(label, col, 0, 1, 1)
        current = today()
        for row, week in enumerate(calendar.Calendar(firstweekday=6).monthdayscalendar(self.year, self.month), 1):
            for col, day in enumerate(week):
                label = Gtk.Label(label=f'{day:2}' if day else '  ')
                if day and (self.year, self.month, day) == (current.year, current.month, current.day):
                    label.get_style_context().add_class('today')
                self.grid.attach(label, col, row, 1, 1)
        self.grid.show_all()
        self.win.resize(1, 1)

    def navigate(self, _button, event, delta):
        if event.button == 1:
            self.year, self.month = shift_month(self.year, self.month, delta * (12 if event.state & Gdk.ModifierType.SHIFT_MASK else 1))
            self.render()
        return True

    def refresh_monitors(self):
        result = subprocess.run(['hyprctl', '-j', 'monitors'], capture_output=True, text=True, timeout=1)
        self.monitors = json.loads(result.stdout)
        self.monitor_refresh = time.monotonic()

    def poll(self):
        try:
            now = time.monotonic()
            if now - self.monitor_refresh > 5:
                self.refresh_monitors()
            result = subprocess.run(['hyprctl', '-j', 'cursorpos'], capture_output=True, text=True, timeout=1)
            pos = json.loads(result.stdout)
            x, y = pos['x'], pos['y']
            self.measure.set_text(dt.datetime.now().strftime(' %H:%M'))
            clock_width = self.measure.get_preferred_width()[1] + 32
            hit = None
            for monitor in self.monitors:
                width, height = monitor['width'], monitor['height']
                if monitor.get('transform', 0) % 2:
                    width, height = height, width
                right = monitor['x'] + round(width / monitor['scale']) - 29
                top = monitor['y'] + 6
                if right - clock_width <= x <= right and top + 8 <= y <= top + 36:
                    hit = monitor
                    break
            inside_popup = False
            if self.visible:
                width, height = self.win.get_size()
                inside_popup = self.popup_right - width <= x <= self.popup_right and self.popup_top <= y <= self.popup_top + height
            if hit or inside_popup:
                self.last_inside = now
                if not self.visible and hit:
                    if self.hover_since is None:
                        self.hover_since = now
                    if now - self.hover_since >= 0.3:
                        self.open(hit)
            else:
                self.hover_since = None
                if self.visible and now - self.last_inside > 0.35:
                    self.win.hide()
                    self.visible = False
        except (OSError, ValueError, KeyError, subprocess.TimeoutExpired):
            pass
        return True

    def open(self, monitor):
        display = Gdk.Display.get_default()
        for index in range(display.get_n_monitors()):
            candidate = display.get_monitor(index)
            geometry = candidate.get_geometry()
            if geometry.x == monitor['x'] and geometry.y == monitor['y']:
                GtkLayerShell.set_monitor(self.win, candidate)
                break
        width = monitor['height'] if monitor.get('transform', 0) % 2 else monitor['width']
        self.popup_right = monitor['x'] + round(width / monitor['scale']) - 12
        self.popup_top = monitor['y'] - 1
        GtkLayerShell.set_margin(self.win, GtkLayerShell.Edge.RIGHT, 12)
        GtkLayerShell.set_margin(self.win, GtkLayerShell.Edge.TOP, -1)
        current = today()
        self.year, self.month = current.year, current.month
        self.render()
        self.win.show_all()
        self.visible = True

if __name__ == '__main__':
    CalendarPopup()
    Gtk.main()
