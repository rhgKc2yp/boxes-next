/* xml-editor-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/xml-editor-page.ui")]
public class UI.XMLEditorPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned GtkSource.Buffer xml_buffer;

    private string? domain_xml { get; private set; }

    /* Emitted when the VM config has been changed. */
    public signal void changed ();

    construct {
        GtkSource.init ();
        xml_buffer.style_scheme = GtkSource.StyleSchemeManager.get_default().get_scheme ("oblivion");
        xml_buffer.language = GtkSource.LanguageManager.get_default ().get_language ("xml");

        /* Reset page when config changes. */
        changed.connect (setup_page);

        save_button.visible = true;
        save_button.clicked.connect (save_xml_config);
        header_bar.show_start_title_buttons = header_bar.show_end_title_buttons = false;
    }

    public void set_machine (Virt.Machine machine) {
        this.machine = machine;

        machine.info.bind_property ("title", this, "title", GLib.BindingFlags.SYNC_CREATE);

        setup_page ();
    }

    private void setup_page () {
        domain_xml = machine.editor.get_xml () ?? "";
        xml_buffer.set_text (domain_xml, domain_xml.length);

        info_button.visible = true;
        info_button.clicked.connect (() => {
            Gtk.show_uri (Boxes.app.active_window, "https://libvirt.org/formatdomain.html", 0);
        });
    }

    private async void save_xml_config () {
        domain_xml = xml_buffer.text;

        try {
            machine.editor.set_xml (domain_xml);
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (_("Failed to save XML: %s").printf (error.message)));
        }

        update_save_button_sensitivity ();
        changed ();
    }

    [GtkCallback]
    private void update_save_button_sensitivity () {
        save_button.sensitive = (xml_buffer.text != domain_xml);
    }
}
