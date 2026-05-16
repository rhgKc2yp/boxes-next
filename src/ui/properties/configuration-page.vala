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
public class UI.MachineConfigurationPage : Adw.NavigationPage {
    private Virt.MachineEditor machine_editor;
    private Virt.MachineInfo machine_info;

    [GtkChild]
    private unowned Adw.ComboRow boot_devices_row;
    [GtkChild]
    private unowned Gtk.Label info_label;
    [GtkChild]
    private unowned Gtk.Button save_button;
    [GtkChild]
    private unowned Adw.ToastOverlay toast_overlay;

    [GtkChild]
    private unowned Adw.ViewStack stack;

    [GtkChild]
    private unowned GtkSource.Buffer xml_buffer;

    private const string config_view_info_label =
        _("Boxes uses Libvirt for managing virtual machine configurations. Adjust the domain properties to customize your box.");
    private const string libvirt_domain_xml_docs_url =
        "https://libvirt.org/formatdomain.html#element-and-attribute-overview";
    private string xml_view_info_label =
        _("Boxes uses Libvirt for managing virtual machine configurations. <a href='%s'>Learn more about the Libvirt Domain XML format</a>".printf (libvirt_domain_xml_docs_url));

    private string? domain_xml { get; private set; }

    /* Emitted when the VM config has been changed. */
    public signal void changed ();

    construct {
        GtkSource.init ();
        xml_buffer.style_scheme = GtkSource.StyleSchemeManager.get_default().get_scheme ("oblivion");
        xml_buffer.language = GtkSource.LanguageManager.get_default ().get_language ("xml");

        /* Reset page when config changes. */
        changed.connect (setup_page);
    }

    public void set_machine (Virt.Machine machine) {
        this.machine_editor = machine.editor;
        this.machine_info = machine.info;
        machine.info.bind_property ("title", this, "title", GLib.BindingFlags.SYNC_CREATE);

        setup_page ();
    }

    private void setup_page () {
        domain_xml = machine_editor.get_xml () ?? "";
        xml_buffer.set_text (domain_xml, domain_xml.length);

        update_info_label ();

        setup_boot_devices_row ();
    }

    private void setup_boot_devices_row () {
        Gtk.Expression expression = new Gtk.PropertyExpression (typeof (Virt.BootOption), null, "title");
        boot_devices_row.set_expression (expression);

        boot_devices_row.set_model (machine_info.get_bootable_devices ());

        boot_devices_row.notify["selected"].connect (() => {
          save_button.sensitive = true;
        });
    }

    [GtkCallback]
    private async void save_xml_config () {
        domain_xml = xml_buffer.text;

        try {
            machine_editor.set_xml (domain_xml);
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (_("Failed to save XML: %s").printf (error.message)));
        }

        var selected = (Virt.BootOption)boot_devices_row.get_selected_item ();
        if (selected != null)
            machine_editor.set_boot_device (selected.device);

        update_save_button_sensitivity ();
        changed ();
    }

    [GtkCallback]
    private void update_save_button_sensitivity () {
        save_button.sensitive = (xml_buffer.text != domain_xml);
    }

    [GtkCallback]
    private void update_info_label () {
        if (stack.get_visible_child_name () == "configuration")
            info_label.label = config_view_info_label;
        else
            info_label.label = xml_view_info_label;
    }
}
