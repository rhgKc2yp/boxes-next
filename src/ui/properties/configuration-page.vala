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
    private string? domain_xml { get; private set; }

    /* Emitted when the VM config has been changed. */
    public signal void changed ();

    [GtkChild]
    private unowned Adw.SpinRow vcpus_row;

    construct {
        needs_shutdown = true;
    }

    public override void setup_page () {
        info_button.visible = true;
        info_button.clicked.connect (() => { open_help ("vm-config-page"); });

        var broker = Virt.Broker.get_default ();
        try {
            vcpus_row.set_range (1, broker.host_resources.cpus);
            vcpus_row.set_value (machine.info.get_vcpus ());
            vcpus_row.notify["value"].connect (update_vcpus);
        } catch (GLib.Error error) {
            warning ("Failed to query number of vCPUs: %s", error.message);
            vcpus_row.visible = false; // FIXME: hide whole processor group instead?
        }
    }

    [GtkCallback]
    private void show_xml_editor_page () {
        var navigation = this.get_ancestor (typeof (Adw.NavigationView)) as Adw.NavigationView;
        var page = new UI.XMLEditorPage () {
            machine = this.machine,
        };

        navigation.push (page);
    }

    private void update_vcpus () {
        try {
            machine.editor.set_vcpus ((uint64)vcpus_row.value);
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (_("Failed to update vCPUs: %s").printf (error.message)));
        }
    }
}
