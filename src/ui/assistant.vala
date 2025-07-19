/* assistant.vala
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
 * The page where a machine is configured before creation
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/assistant.ui")]
public class Boxes.Assistant : Adw.Dialog {
    private Virt.VMCreator vm_creator;

    [GtkChild]
    private unowned Adw.NavigationView navigation;

    [GtkChild]
    private unowned Adw.EntryRow name_row;
    [GtkChild]
    private unowned Gtk.Label duplicate_name_label;
    [GtkChild]
    private unowned Boxes.RamRow ram_row;
    [GtkChild]
    private unowned Boxes.DiskRow disk_row;

    [GtkChild]
    private unowned Boxes.OsRow os_row;

    [GtkChild]
    private unowned Adw.ButtonRow create_button;

    [GtkChild]
    private unowned Adw.ToggleGroup firmware_toggle_group;

    public Assistant (Virt.SourceMedia source_media) {
        vm_creator = new Virt.VMCreator (source_media);

        vm_creator.bind_property ("title", name_row, "text",
                                  GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

        vm_creator.bind_property ("ram-memory", ram_row, "value",
                                  GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);
        vm_creator.bind_property ("disk-size", disk_row, "value",
                                  GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

        os_row.os = vm_creator.os;
    }

    [GtkCallback]
    private async void create () {
        vm_creator.use_uefi = firmware_toggle_group.get_active_name () == "uefi";
        create_button.visible = sensitive = false;

        try {
            yield Boxes.libvirt_broker.create_vm (vm_creator);
        } catch (Boxes.VMCreationError error) {
            warning ("Failed to create virtual machine: %s", error.message);
            // TODO: propagate this error to the UI
            create_button.visible = sensitive = true;
        }

        vm_creator.created.connect (force_close);
    }

    [GtkCallback]
    private void on_os_selected (Osinfo.Os os) {
        vm_creator.os = os_row.os = os;

        navigation.pop ();
    }

    [GtkCallback]
    private void detect_duplicate_machine_title () {
        Boxes.libvirt_broker.foreach_machine ((machine) => {
            string title = name_row.text.chomp ();
            bool duplicate = machine.title == title;

            create_button.sensitive = !duplicate;
            duplicate_name_label.visible = duplicate;
        });
    }
}
