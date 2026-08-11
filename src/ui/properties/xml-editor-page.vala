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
    private Gtk.Button save_button;
    [GtkChild]
    private unowned GtkSource.Buffer xml_buffer;

    private string? domain_xml { get; private set; }

    /* Emitted when the VM config has been changed. */
    public signal void changed ();

    construct {
        GtkSource.init ();
        xml_buffer.style_scheme = GtkSource.StyleSchemeManager.get_default().get_scheme ("oblivion");
        xml_buffer.language = GtkSource.LanguageManager.get_default ().get_language ("xml");

        save_button = new Gtk.Button () {
            label = _("_Save"),
            use_underline = true,
            visible = true
        };
        save_button.add_css_class ("suggested-action");
        save_button.clicked.connect (save_xml_config);
        header_bar.pack_end (save_button);

        /* Reset page when config changes. */
        changed.connect (setup_page);
    }

    public override void setup_page () {
        domain_xml = machine.editor.get_xml () ?? "";
        xml_buffer.set_text (domain_xml, domain_xml.length);

        info_button.visible = true;
        info_button.clicked.connect (() => {
            var launcher = new Gtk.UriLauncher ("https://libvirt.org/formatdomain.html");
            launcher.launch.begin (Boxes.app.active_window, null);
        });
    }

    private async void save_xml_config () {
        try {
            machine.editor.set_xml (xml_buffer.text);
            domain_xml = xml_buffer.text;

            changed ();
        } catch (GLib.Error error) {
            var dialog = new Adw.AlertDialog (_("Failed to Save Configuration"), error.message);
            dialog.add_responses ("cancel", _("Cancel"), "retry", _("Retry"));

            dialog.set_response_appearance ("cancel", Adw.ResponseAppearance.DESTRUCTIVE);
            dialog.set_default_response ("cancel");
            dialog.set_close_response ("cancel");

            string response = yield dialog.choose (this, null);
            if (response == "cancel") {
                xml_buffer.set_text (domain_xml, domain_xml.length);
            }
        }

        update_save_button_sensitivity ();
    }

    [GtkCallback]
    private void update_save_button_sensitivity () {
        save_button.sensitive = (xml_buffer.text != domain_xml);
    }
}
