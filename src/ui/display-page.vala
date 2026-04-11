/* display-page.vala
 *
 * Copyright 2023 Red Hat, Inc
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
using Mks;

/**
 * {@link Adw.NavigationPage} that hosts the {@link Mks.Display} widget for a virtual machine.
 */

[GtkTemplate (ui = "/org/gnome/Boxes/display-page.ui")]
public class Boxes.DisplayPage : Adw.NavigationPage {
    [GtkChild]
    private unowned Gtk.Label size_label;
    [GtkChild]
    private unowned Mks.Display mks_display;
    [GtkChild]
    private unowned Boxes.MachineActionsMenu machine_actions_menu;

    private Mks.Screen screen;
    private Mks.Session session;

    private Virt.Machine machine;

    static construct {
        install_action ("display.take-screenshot", null,
                        (Gtk.WidgetActionActivateFunc) take_screenshot_action);
    }

    public DisplayPage (Virt.Machine machine) throws Boxes.DisplayError {
        this.machine = machine;
        machine.info.bind_property ("title", this, "title",
                                    GLib.BindingFlags.SYNC_CREATE);

        try {
            if (machine.display_connection == null)
                throw new Boxes.DisplayError.MKS_SESSION (_("No available connection to DBus display"));

            this.session = new Mks.Session.for_connection_sync (machine.display_connection, null);
            this.screen = this.session.ref_screen ();

            this.mks_display.set_screen (this.screen);

            var picture = this.mks_display.get_first_child ();
            picture.set_cursor (new Gdk.Cursor.from_name ("default", null));
        } catch (GLib.Error error) {
            throw new Boxes.DisplayError.MKS_SESSION (error.message);
        }

        update_machine_actions_menu ();

        Boxes.app.active_window.notify["default-width"].connect (show_resize_overlay);
        Boxes.app.active_window.notify["default-height"].connect (show_resize_overlay);
    }

    private void show_resize_overlay () {
        int width = mks_display.get_size (Gtk.Orientation.HORIZONTAL);
        int height = mks_display.get_size (Gtk.Orientation.VERTICAL);
        size_label.label = ("%d × %d").printf (width, height); // Using THIN SPACE (U+2009) and U+00D7

        size_label.visible = true;
        GLib.Timeout.add_seconds (1, () => {
            size_label.visible = false;

            return GLib.Source.REMOVE;
        });
    }

    private void take_screenshot_action (string action_name, Variant? param) {
        var paintable = new Gtk.WidgetPaintable (mks_display);
        int width = mks_display.get_width ();
        int height = mks_display.get_height ();

        var snapshot = new Gtk.Snapshot ();
        paintable.snapshot (snapshot, width, height);

        var node = snapshot.to_node ();
        if (node == null) {
            warning ("Failed to take screenshot: empty snapshot");
            return;
        }

        var renderer = get_native ().get_renderer ();
        var texture = renderer.render_texture (node, null);

        var now = new GLib.DateTime.now_local ();
        string datetime_string = now.format ("%Y-%m-%d %H-%M-%S");
        string dir = Path.build_filename (Environment.get_home_dir (),
                                          _("Pictures"),
                                          _("Screenshots"));
        DirUtils.create_with_parents (dir, 0755);
        string path = Path.build_filename (dir,
                                           _("Screenshot From %s.png").printf (datetime_string));
        texture.save_to_png (path);

        var clipboard = get_native ().get_display ().get_clipboard ();
        clipboard.set_texture (texture);

        var file = GLib.File.new_for_path (path);
        var notification = new GLib.Notification (_("Screenshot captured"));
        notification.set_body (_("You can paste the image from the clipboard"));
        notification.set_icon (texture);
        var file_uri = new GLib.Variant.string (file.get_uri ());
        notification.add_button_with_target_value (_("Show in Files"),
                                                   "app.show-in-files",
                                                   file_uri);
        Boxes.app.send_notification ("screenshot", notification);
    }

    private void update_machine_actions_menu () {
        machine_actions_menu.display_menu.append (_("Take Screenshot"),
                                                  "display.take-screenshot");

        machine_actions_menu.collection_menu.remove_all ();
        machine_actions_menu.delete_menu.remove_all ();
        machine_actions_menu.machine = machine;
    }

    public override bool grab_focus () {
        return this.mks_display.grab_focus ();
    }
}

public errordomain Boxes.DisplayError {
    MKS_SESSION,
}
