/* base-properties-page.vala
 *
 * Copyright 2026 Red Hat
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 *
 * Author(s):
 *  Felipe Borges <felipeborges@gnome.org>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

[GtkTemplate (ui = "/org/gnome/Boxes/properties/base-properties-page.ui")]
public abstract class UI.BasePropertiesPage : Adw.NavigationPage {
    private Virt.Machine _machine;
    public Virt.Machine machine {
        get {
            return _machine;
        }

        set {
            _machine = value;

            banner.revealed = machine.info.is_running;
            machine.info.bind_property ("is-running", banner, "revealed",
                                        GLib.BindingFlags.SYNC_CREATE);
            machine.info.bind_property ("is-running", child, "sensitive",
                                        GLib.BindingFlags.SYNC_CREATE |
                                        GLib.BindingFlags.INVERT_BOOLEAN);

            setup_page ();
        }
    }

    [GtkChild]
    public unowned Adw.HeaderBar header_bar;
    [GtkChild]
    public unowned Gtk.Button save_button;
    [GtkChild]
    public unowned Gtk.Button info_button;
    [GtkChild]
    public unowned Adw.Banner banner;
    [GtkChild]
    public unowned Adw.ToastOverlay toast_overlay;

    public new Gtk.Widget child {
        get {
            return toast_overlay.child;
        }

        protected set {
            toast_overlay.child = value;
        }
    }

    public abstract void setup_page ();

    [GtkCallback]
    private void shutdown_machine () {
        try {
            machine.force_shutdown ();

            machine.stopped.connect (() => {
                toast_overlay.add_toast (new Adw.Toast ("'%s' has stopped".printf (machine.info.title)));
            });
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (error.message));
        }

        child.sensitive = true;
    }

    construct {
    }
}
