/* display-page.vala
 *
 * Copyright 2023 Red Hat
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
public class UI.DisplayPage : Adw.NavigationPage {
    [GtkChild]
    private unowned Adw.ToolbarView toolbar_view;
    [GtkChild]
    private unowned Gtk.Revealer headerbar_revealer;
    [GtkChild]
    private unowned Gtk.Label fullscreen_label;
    [GtkChild]
    private unowned Gtk.Label size_label;
    [GtkChild]
    private unowned Gtk.Stack stack;
    [GtkChild]
    private unowned Mks.Display mks_display;
    [GtkChild]
    private unowned Adw.WindowTitle window_title;
    [GtkChild]
    private unowned UI.MachineActionsMenu machine_actions_menu;

    private Mks.Screen screen;
    private Mks.Session session;
    private Mks.Keyboard keyboard;

    private Gdk.Toplevel toplevel;
    private ulong shortcuts_inhibited_id;

    private Virt.Machine machine;
    private GLib.Menu send_key_submenu;

    private struct KeyCombo {
        uint[] qemu_keycodes;
        string label;

        public string get_action_id () {
            return label.down ().replace ("+", "-");
        }
    }

    private const uint QEMU_CTRL = 0x1d;
    private const uint QEMU_ALT = 0x38;
    private const uint QEMU_LSHIFT = 0x2a;
    private const uint QEMU_RSHIFT = 0x36;
    private const uint QEMU_RCTRL = 0x9d;
    private const uint QEMU_RALT = 0xb8;
    private const uint QEMU_LMETA = 0xdb;
    private const uint QEMU_RMETA = 0xdc;

    private const uint[] MODIFIER_KEYCODES = {
        QEMU_CTRL, QEMU_ALT, QEMU_LSHIFT,
        QEMU_RSHIFT, QEMU_RCTRL, QEMU_RALT,
        QEMU_LMETA, QEMU_RMETA,
    };

    private KeyCombo[] KEY_COMBOS = {
        { {QEMU_CTRL, QEMU_ALT, 0x3b}, "Ctrl+Alt+F1" },
        { {QEMU_CTRL, QEMU_ALT, 0x3c}, "Ctrl+Alt+F2" },
        { {QEMU_CTRL, QEMU_ALT, 0x3d}, "Ctrl+Alt+F3" },
        { {QEMU_CTRL, QEMU_ALT, 0x3e}, "Ctrl+Alt+F4" },
        { {QEMU_CTRL, QEMU_ALT, 0x3f}, "Ctrl+Alt+F5" },
        { {QEMU_CTRL, QEMU_ALT, 0x40}, "Ctrl+Alt+F6" },
        { {QEMU_CTRL, QEMU_ALT, 0x41}, "Ctrl+Alt+F7" },
        { {QEMU_CTRL, QEMU_ALT, 0x42}, "Ctrl+Alt+F8" },
        { {QEMU_CTRL, QEMU_ALT, 0x43}, "Ctrl+Alt+F9" },
        { {QEMU_CTRL, QEMU_ALT, 0x44}, "Ctrl+Alt+F10" },
        { {QEMU_CTRL, QEMU_ALT, 0x57}, "Ctrl+Alt+F11" },
        { {QEMU_CTRL, QEMU_ALT, 0x58}, "Ctrl+Alt+F12" },
    };

    construct {
        var send_key_menu = new GLib.Menu ();
        for (int i = 0; i < KEY_COMBOS.length; i++) {
            var action = "display.send-key('%s')".printf (KEY_COMBOS[i].get_action_id ());
            send_key_menu.append (_(KEY_COMBOS[i].label), action);
        }

        send_key_submenu = new GLib.Menu ();
        send_key_submenu.append_submenu (_("Send Key"), send_key_menu);
    }

    static construct {
        install_action ("display.take-screenshot", null,
                        (Gtk.WidgetActionActivateFunc) take_screenshot_action);
        install_action ("display.send-file", null,
                        (Gtk.WidgetActionActivateFunc) send_file_action);
        install_action ("display.send-key", "s",
                        (Gtk.WidgetActionActivateFunc) send_key_action);
    }

    public DisplayPage (Virt.Machine machine) {
        this.machine = machine;
        machine.info.bind_property ("title", this, "title",
                                    GLib.BindingFlags.SYNC_CREATE);
        machine.info.bind_property ("title", window_title, "title",
                                    GLib.BindingFlags.SYNC_CREATE);

        machine.started.connect (() => {
            stack.set_visible_child (mks_display);
        });

        if (machine.info.is_running)
            stack.set_visible_child (mks_display);
    }

    public async void setup () throws UI.DisplayError {
        try {
            if (machine.display_connection == null)
                throw new UI.DisplayError.MKS_SESSION (_("No available connection to DBus display"));

            var transport = new Mks.DBusTransport (machine.display_connection, "org.qemu");

            /* Mks.Session connects to the transport asynchronously. Its C constructor
               returns a Dex.Future rather than the session, so construct it plainly
               and drive the GAsyncInitable that libmks implements. */
            session = (Mks.Session) GLib.Object.new (typeof (Mks.Session),
                                                     "transport", transport);
            yield ((GLib.AsyncInitable) session).init_async (GLib.Priority.DEFAULT, null);

            screen = session.dup_primary_screen ();
            if (screen == null)
                throw new UI.DisplayError.MKS_SESSION (_("The display session has no screen"));

            keyboard = screen.get_keyboard ();
            mks_display.set_screen (this.screen);

            var picture = this.mks_display.get_first_child ();
            picture.set_cursor (new Gdk.Cursor.from_name ("default", null));
        } catch (GLib.Error error) {
            throw new UI.DisplayError.MKS_SESSION (error.message);
        }

        update_machine_actions_menu ();

        machine.notify["agent-connected"].connect (() => {
            this.action_set_enabled ("display.send-file", machine.agent_connected);
        });
        this.action_set_enabled ("display.send-file", machine.agent_connected);

        var focus_controller = new Gtk.EventControllerFocus ();
        focus_controller.leave.connect (release_modifier_keys);
        mks_display.add_controller (focus_controller);

        // libmks grabs the keyboard (inhibits system shortcuts) when the display
        // is clicked, and releases it on its ungrab trigger. It exposes no grab
        // signal, so we track the toplevel's shortcuts-inhibited state instead,
        // which flips exactly when the compositor grants/revokes the grab.
        mks_display.realize.connect (connect_grab_hint);
        mks_display.unrealize.connect (disconnect_grab_hint);
        if (mks_display.get_realized ())
            connect_grab_hint ();

        Boxes.app.active_window.notify["default-width"].connect (show_resize_overlay);
        Boxes.app.active_window.notify["default-height"].connect (show_resize_overlay);
        Boxes.app.active_window.notify["fullscreened"].connect (show_fullscreen_overlay);
    }

    private void show_fullscreen_overlay () {
        bool fullscreen = Boxes.app.active_window.fullscreened;

        /* In fullscreen the header floats over the display so it can be revealed
           on pointer-to-top without pushing the guest content down; otherwise it
           sits above the content as usual. */
        toolbar_view.extend_content_to_top_edge = fullscreen;

        /* The "raised" top-bar style gives it an opaque background so it stays readable over the display content. */
        toolbar_view.top_bar_style =
            fullscreen ? Adw.ToolbarStyle.RAISED : Adw.ToolbarStyle.FLAT;
        headerbar_revealer.reveal_child = !fullscreen;

        if (!fullscreen)
            return;

        fullscreen_label.visible = true;
        GLib.Timeout.add_seconds (2, () => {
            fullscreen_label.visible = false;

            return GLib.Source.REMOVE;
        });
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

    private void send_key_action (string action_name, Variant? param) {
        if (keyboard == null) {
            warning ("Keyboard not available");
            return;
        }

        string action_id = param.get_string ();
        int index = -1;

        for (int i = 0; i < KEY_COMBOS.length; i++) {
            if (KEY_COMBOS[i].get_action_id () == action_id) {
                index = i;
                break;
            }
        }

        if (index == -1) {
            warning ("Unknown key combination: %s", action_id);
            return;
        }

        try {
            foreach (uint keycode in KEY_COMBOS[index].qemu_keycodes) {
                keyboard.press (keycode);
            }

            foreach (uint keycode in KEY_COMBOS[index].qemu_keycodes) {
                keyboard.release (keycode);
            }
        } catch (GLib.Error error) {
            warning ("Failed to send key combination: %s", error.message);
        }
    }

    private void send_file_action (string action_name, Variant? param) {
        var file_dialog = new Gtk.FileDialog ();
        file_dialog.title = _("Select File to Send");

        file_dialog.open_multiple.begin (Boxes.app.active_window, null, (obj, res) => {
            try {
                var files = file_dialog.open_multiple.end (res);
                if (files == null)
                    return;

                GLib.List<string> uris = null;
                for (uint i = 0; i < files.get_n_items (); i++) {
                    var file = files.get_item (i) as GLib.File;
                    uris.append (file.get_uri ());
                }

                machine.transfer_files (uris);
            } catch (GLib.Error error) {
                if (error.code != Gtk.DialogError.DISMISSED)
                    warning ("Failed to send file: %s", error.message);
            }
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
        machine_actions_menu.display_menu.append (_("Send File"),
                                                  "display.send-file");
        machine_actions_menu.display_menu.append_section (null, send_key_submenu);

        machine_actions_menu.collection_menu.remove_all ();
        machine_actions_menu.delete_menu.remove_all ();
        machine_actions_menu.machine = machine;
    }

    private void connect_grab_hint () {
        var surface = mks_display.get_native ()?.get_surface ();
        if (!(surface is Gdk.Toplevel))
            return;

        toplevel = (Gdk.Toplevel) surface;
        shortcuts_inhibited_id =
            toplevel.notify["shortcuts-inhibited"].connect (update_grab_hint);
        update_grab_hint ();
    }

    private void disconnect_grab_hint () {
        if (toplevel != null && shortcuts_inhibited_id != 0) {
            toplevel.disconnect (shortcuts_inhibited_id);
            shortcuts_inhibited_id = 0;
        }
        toplevel = null;

        window_title.subtitle = "";
    }

    private void update_grab_hint () {
        bool grabbed = toplevel != null && toplevel.shortcuts_inhibited;
        if (!grabbed) {
            window_title.subtitle = "";
            return;
        }

        string accel = "Ctrl+Alt+G";
        var trigger = mks_display.get_ungrab_trigger ();
        if (trigger != null)
            accel = trigger.to_label (get_display ());

        // Translators: %s is a keyboard shortcut, e.g. "Ctrl+Alt+G".
        window_title.subtitle = _("Press %s to release the keyboard").printf (accel);
    }

    private void release_modifier_keys () {
        if (keyboard == null)
            return;

        foreach (uint keycode in MODIFIER_KEYCODES) {
            try {
                keyboard.release (keycode);
            } catch (GLib.Error error) {
                debug ("Failed to release modifier key 0x%x: %s", keycode, error.message);
            }
        }
    }

    public override bool grab_focus () {
        return this.mks_display.grab_focus ();
    }

    [GtkCallback]
    private bool on_key_pressed (uint keyval, uint keycode, Gdk.ModifierType state) {
        if (keyval == Gdk.Key.F11) {
            toggle_fullscreen ();

            return Gdk.EVENT_STOP;
        }

        return Gdk.EVENT_PROPAGATE;
    }

    /* In fullscreen, moving the pointer within REVEAL_EDGE px of the top reveals
       the header. Moving below the revealed header's height hides it again. The
       gap between the two is for keeping the header itself revealed. */
    private const int REVEAL_EDGE = 10;
    [GtkCallback]
    private void on_display_motion (double x, double y) {
        if (!Boxes.app.active_window.fullscreened)
            return;

        if (y <= REVEAL_EDGE)
            headerbar_revealer.reveal_child = true;
        else if (y > headerbar_revealer.get_height ())
            headerbar_revealer.reveal_child = false;
    }

    [GtkCallback]
    private void toggle_fullscreen () {
        Boxes.app.active_window.fullscreened = !Boxes.app.active_window.fullscreened;
    }
}

public errordomain UI.DisplayError {
    MKS_SESSION,
}
