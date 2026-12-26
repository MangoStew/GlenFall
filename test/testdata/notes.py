# A desktop's notifications, for background-test.sh: writes what comes to the file
# FILE, and clicks the last with an action once FILE.click is there.
import os, sys
from gi.repository import Gio, GLib

XML = """<node><interface name="org.freedesktop.Notifications">
<method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="CloseNotification"><arg type="u" direction="in"/></method>
</interface></node>"""
NAME, PATH = "org.freedesktop.Notifications", "/org/freedesktop/Notifications"
last = count = 0


def put(s):
    with open(sys.argv[1], "a") as f:
        f.write(s + "\n")


def call(c, sender, path, iface, method, args, inv):
    global last, count
    a = args.unpack()
    if method == "Notify":
        count += 1
        if a[5]:
            last = count
        put(f"{count} {a[3]}: {a[4]} actions={','.join(a[5])} {a[6]}")
        inv.return_value(GLib.Variant("(u)", (count,)))
    else:
        put(f"closed {a[0]}")
        inv.return_value(None)
        c.emit_signal(None, PATH, NAME, "NotificationClosed", GLib.Variant("(uu)", (a[0], 3)))


def look():
    if last and os.path.exists(sys.argv[1] + ".click"):
        os.unlink(sys.argv[1] + ".click")
        bus.emit_signal(None, PATH, NAME, "ActionInvoked", GLib.Variant("(us)", (last, "default")))
    return True


def named(c, name):
    global bus
    bus = c
    c.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], call, None, None)
    put("ready")


Gio.bus_own_name(Gio.BusType.SESSION, NAME, 0, named, None, None)
GLib.timeout_add(50, look)
GLib.MainLoop().run()
