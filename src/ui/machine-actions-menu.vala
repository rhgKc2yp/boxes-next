/* machine-actions-menu.vala
 *
 * Copyright 2025 Red Hat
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

/**
 * It is the menu of actions for a single box
 */
[GtkTemplate (ui = "/org/gnome/Boxes/machine-actions-menu.ui")]
public class UI.MachineActionsMenu : Adw.Bin {
    public unowned Virt.Machine machine { get; set; }
    public GLib.Menu display_menu = new GLib.Menu ();
    public GLib.Menu collection_menu = new GLib.Menu ();
    public GLib.Menu delete_menu = new GLib.Menu ();

    [GtkChild]
    private unowned Adw.AlertDialog delete_machine_dialog;

    static construct {
        install_action ("machine-actions.open-in-new-window", null,
                        (Gtk.WidgetActionActivateFunc) open_in_new_window);
        install_action ("machine-actions.force-shutdown", null,
                        (Gtk.WidgetActionActivateFunc) force_shutdown);
        install_action ("machine-actions.open-properties", null,
                        (Gtk.WidgetActionActivateFunc) open_properties);
        install_action ("machine-actions.export", null,
                        (Gtk.WidgetActionActivateFunc) export_machine);
        install_action ("machine-actions.delete", null,
                        (Gtk.WidgetActionActivateFunc) delete_machine);
    }

    construct {
        collection_menu.append (_("Open in _New Window"), "machine-actions.open-in-new-window");

        var common_menu = new GLib.Menu ();
        common_menu.append (_("Force Shutdown"), "machine-actions.force-shutdown");
        common_menu.append (_("Properties"), "machine-actions.open-properties");

        var menu = new GLib.Menu ();
        menu.append_section (null, display_menu);
        menu.append_section (null, collection_menu);
        menu.append_section (null, common_menu);
        menu.append_section (null, delete_menu);

        var menu_button = this.child as Gtk.MenuButton;
        menu_button.menu_model = menu;

        notify["machine"].connect (sync_actions_with_machine_state);
        sync_actions_with_machine_state ();
    }

    private void sync_actions_with_machine_state () {
        if (machine == null)
            return;

        delete_menu.remove_all ();
        if (machine.storage != null && machine.storage.is_internal)
            delete_menu.append ("Export…", "machine-actions.export");
        delete_menu.append (_("_Delete…"), "machine-actions.delete");

        machine.info.notify["is-running"].connect (update_actions_for_running_state);
        update_actions_for_running_state ();
    }

    private void update_actions_for_running_state () {
        action_set_enabled ("machine-actions.force-shutdown", machine.info.is_running);
        action_set_enabled ("machine-actions.export", !machine.info.is_running);
        action_set_enabled ("machine-actions.delete", !machine.info.is_running);
    }

    private void open_in_new_window (string action_name, Variant? param) {
        UI.Window new_window = new UI.Window (Boxes.app);

        new_window.present ();
        new_window.connect_to_display.begin (machine, false);
    }

    private void force_shutdown (string action_name, Variant? param) {
        try {
            machine.force_shutdown ();
        } catch (GLib.Error error) {
            warning ("Failed to force shutdown: %s", error.message);
            // This will rarely fail, and there's nothing we can do about it.
        }
    }

    private void open_properties (string action_name, Variant? param) {
        Boxes.main_window.open_machine_properties (machine);
    }

    private void export_machine (string action_name, Variant? param) {
        export_machine_to_file.begin ();
    }

    private async void export_machine_to_file () {
        var file_dialog = new Gtk.FileDialog ();
        file_dialog.set_initial_name (machine.name + ".qcow2");

        var filter = new Gtk.FileFilter ();
        filter.add_mime_type ("application/x-qemu-disk");
        file_dialog.set_default_filter (filter);

        try {
            var file = yield file_dialog.save (Boxes.app.active_window,
                                               Boxes.app.cancellable);
            yield machine.export (file.get_path ());

            var notification = new GLib.Notification (_("Box '%s' exported").printf (machine.name));
            notification.set_body (machine.info.title);
            var file_uri = new GLib.Variant.string (file.get_uri ());
            notification.add_button_with_target_value ("Show in Files",
                                                       "app.show-in-files",
                                                       file_uri);
            Boxes.app.send_notification ("export", notification);
        } catch (GLib.Error error) {
            warning ("Failed to export virtual machine: %s", error.message);
        }
    }

    private void delete_machine (string action_name, Variant? param) {
        /* Translators: '%s' is a virtual machine name/title. */
        delete_machine_dialog.set_heading (_("Delete '%s'?").printf (machine.info.title));
        delete_machine_dialog.present (Boxes.app.active_window);
    }

    [GtkCallback]
    private async void on_delete_virtual_machine_response_cb () {
        try {
            yield machine.delete ();
        } catch (GLib.Error error) {
            warning (error.message);
            // TODO: show_error page
        }
    }
}
