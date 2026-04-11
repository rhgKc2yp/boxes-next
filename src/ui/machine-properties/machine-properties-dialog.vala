/* machine-properties-dialog.vala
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

/**
 * Dialog for configuring an existing virtual machine.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/machine-properties-dialog.ui")]
public class UI.MachinePropertiesDialog : Adw.Dialog {
    private Virt.Machine machine;

    [GtkChild]
    private unowned Adw.EntryRow name_row;

    [GtkChild]
    private unowned Adw.PreferencesGroup memory_group;
    [GtkChild]
    private unowned UI.RamRow ram_row;
    [GtkChild]
    private unowned UI.DiskRow disk_row;
    [GtkChild]
    private unowned Adw.ComboRow boot_devices_row;

    [GtkChild]
    private unowned Adw.ActionRow cdrom_row;
    [GtkChild]
    private unowned Gtk.Button eject_button;

    public MachinePropertiesDialog (Virt.Machine machine) {
        this.machine = machine;

        machine.info.bind_property ("title", name_row, "text",
                                    GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);
        machine.info.bind_property ("ram-memory", ram_row, "value",
                                    GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

        setup_disk_row ();
        setup_boot_devices_row ();
        setup_cdrom_device_row ();

        if (machine.info.is_running)
           memory_group.description = _("Changes to the settings below take effect after you restart your box.");
    }

    private void setup_disk_row () {
        if (machine.storage == null) {
            disk_row.sensitive = false;

            return;
        }

        try {
            disk_row.value = machine.storage.get_capacity ();
        } catch (GLib.Error error) {
            warning ("Failed to get disk capacity: %s", error.message);
            disk_row.sensitive = false;

            return;
        }

        disk_row.notify["value"].connect (() => {
            try {
                machine.storage.set_capacity (disk_row.value);
            } catch (GLib.Error error) {
                warning ("Failed to set disk capacity: %s", error.message);
            }
        });
    }

    private void setup_boot_devices_row () {
        Gtk.Expression expression = new Gtk.PropertyExpression (typeof (Virt.BootOption), null, "title");
        boot_devices_row.set_expression (expression);

        boot_devices_row.set_model (machine.info.get_bootable_devices ());
    }

    private void setup_cdrom_device_row () {
        var path = machine.info.get_cdrom_device_path ();
        eject_button.visible = path != null;

        if (path == null) {
            cdrom_row.set_title (_("No CD/DVD Image"));

            return;
        }

        GLib.File file = GLib.File.new_for_path (path);
        cdrom_row.set_title (file.get_basename ());
        cdrom_row.set_tooltip_text (path);
    }

    [GtkCallback]
    private void on_boot_device_changed_cb () {
        var selected = (Virt.BootOption)boot_devices_row.get_selected_item ();

        if (selected != null)
            machine.editor.set_boot_device (selected.device);
    }

    [GtkCallback]
    private async void on_select_cdrom_file_clicked () {
        var file_dialog = new Gtk.FileDialog ();

        var filter = new Gtk.FileFilter ();
        file_dialog.set_default_filter (filter);
        foreach (string mime_type in Virt.SourceMedia.INSTALLER_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);
        foreach (string mime_type in Virt.SourceMedia.DISK_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);

        try {
            var file = yield file_dialog.open (Boxes.main_window, null);
            string path = file.get_path ();
            machine.editor.add_cdrom_device (path);

            setup_cdrom_device_row ();
        } catch (GLib.Error error) {
            warning ("Failed to select CDROM device file: %s", error.message);
        }
    }

    [GtkCallback]
    private void on_eject_cdrom_button_clicked_cb () {
        machine.editor.eject_cdrom ();
        setup_cdrom_device_row ();
    }
}
