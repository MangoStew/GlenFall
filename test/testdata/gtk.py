"""A window with buttons, which writes what is pressed to a file: gtk.py 3.0|4.0 FILE"""
import sys, gi
v = sys.argv[1]
gi.require_version("Gtk", v)
from gi.repository import Gtk, GLib
def say(s): open(sys.argv[2], "a").write(s + "\n")
def fill(add, w):
    b = Gtk.Button(label="Save"); b.connect("clicked", lambda *_: say("save")); add(b)
    b = Gtk.Button(label="Save as…"); b.connect("clicked", lambda *_: say("saveas")); add(b)
    b = Gtk.Button(label="Off"); b.set_sensitive(False); add(b)
    c = Gtk.CheckButton(label="Wrap lines"); c.connect("toggled", lambda c: say("wrap %s" % c.get_active())); add(c)
    e = Gtk.Entry(); e.set_placeholder_text("Your name"); e.connect("changed", lambda e: say("name " + e.get_text())); add(e)
    for i in range(2):
        b = Gtk.Button(label="Delete"); b.connect("clicked", lambda *_, i=i: say("delete %d" % i)); add(b)
if v == "4.0":
    app = Gtk.Application(application_id="org.test.G4")
    def act(a):
        w = Gtk.ApplicationWindow(application=a, title="Test GTK 4"); x = Gtk.Box(orientation=1); w.set_child(x); fill(x.append, w)
        d = Gtk.DrawingArea(); d.set_size_request(200, 80); g = Gtk.GestureClick(); g.connect("pressed", lambda g, n, X, Y: say("canvas %d %d" % (X, Y))); d.add_controller(g); x.append(d)
        w.present()
    app.connect("activate", act); app.run([])
else:
    w = Gtk.Window(title="Test GTK 3"); x = Gtk.Box(orientation=1); w.add(x); fill(x.add, w); w.show_all(); w.connect("destroy", Gtk.main_quit); Gtk.main()
