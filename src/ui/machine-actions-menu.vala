/* machine-actions-menu.vala
 *
 * Copyright 2025 Red Hat, Inc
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
public class Boxes.MachineActionsMenu : Adw.Bin {
    public unowned Virt.Machine machine { get; set; }

    [GtkChild]
    private unowned Adw.AlertDialog delete_machine_dialog;

    static construct {
        install_action ("machine-actions.open-in-new-window", null,
                        (Gtk.WidgetActionActivateFunc) open_in_new_window);
        install_action ("machine-actions.force_shutdown", null,
                        (Gtk.WidgetActionActivateFunc) force_shutdown);
        install_action ("machine-actions.open-properties", null,
                        (Gtk.WidgetActionActivateFunc) open_properties);
        install_action ("machine-actions.take-screenshot", null,
                        (Gtk.WidgetActionActivateFunc) take_screenshot);
        install_action ("machine-actions.delete", null,
                        (Gtk.WidgetActionActivateFunc) delete_machine);
    }

    construct {
        notify["machine"].connect (sync_actions_with_machine_state);
        sync_actions_with_machine_state ();
    }

    private void sync_actions_with_machine_state () {
        if (machine == null)
            return;

        machine.notify["is-running"].connect (update_actions_for_running_state);
        update_actions_for_running_state ();
    }

    private void update_actions_for_running_state () {
        action_set_enabled ("machine-actions.force_shutdown", machine.is_running);
        action_set_enabled ("machine-actions.take-screenshot", machine.is_running);

        action_set_enabled ("machine-actions.delete", !machine.is_running);
    }

    private void open_in_new_window (string action_name, Variant? param) {
        Boxes.Window new_window = new Boxes.Window (Boxes.app);

        new_window.present ();
        new_window.connect_to_display.begin (machine, false);
    }

    private void force_shutdown (string action_name, Variant? param) {
        machine.force_shutdown ();
    }

    private void open_properties (string action_name, Variant? param) {
        Boxes.main_window.open_machine_properties (machine);
    }

    private void take_screenshot (string action_name, Variant? param) {
        machine.request_screenshot ();
    }

    private void delete_machine (string action_name, Variant? param) {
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
