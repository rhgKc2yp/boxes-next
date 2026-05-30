/* configuration-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/configuration-page.ui")]
public class UI.MachineConfigurationPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned Adw.ComboRow boot_devices_row;

    private string? domain_xml { get; private set; }

    /* Emitted when the VM config has been changed. */
    public signal void changed ();

    construct {
        save_button.visible = true;
        save_button.clicked.connect (save_config_changes);
        /* Reset page when config changes. */
        changed.connect (setup_page);
    }

    public void set_machine (Virt.Machine machine) {
        this.machine = machine;

        machine.info.bind_property ("title", this, "title", GLib.BindingFlags.SYNC_CREATE);

        setup_page ();
    }

    private void setup_page () {
        info_button.visible = true;
        info_button.clicked.connect (() => { open_help ("vm-config-page"); });
        header_bar.show_start_title_buttons = header_bar.show_end_title_buttons = false;

        setup_boot_devices_row ();
    }

    private void setup_boot_devices_row () {
        Gtk.Expression expression = new Gtk.PropertyExpression (typeof (Virt.BootOption), null, "title");
        boot_devices_row.set_expression (expression);

        boot_devices_row.set_model (machine.info.get_bootable_devices ());

        boot_devices_row.notify["selected"].connect (() => {
          save_button.sensitive = true;
        });
    }

    private void save_config_changes () {
        var selected = (Virt.BootOption)boot_devices_row.get_selected_item ();
        if (selected != null)
            machine.editor.set_boot_device (selected.device);
        save_button.sensitive = false;
    }
}
