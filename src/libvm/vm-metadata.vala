/* vm-metadata.vala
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
 * Manages the metadata attributes of a virtual machine's {@link GVirConfig.Domain}.
 *
 * Our metadata is a key-value store where all values are strings.
 *
 */
public class Virt.MachineMetadata: GLib.Object {
    public const string BOXES_XMLNS = "https://gnomeboxes.org/xmlns";
    private const string GENERIC_OS_LOGO = "generic-os-logo";

    public static string? get_metadata (GVirConfig.Domain config, string xmlns = BOXES_XMLNS) {
        return config.get_custom_xml (xmlns);
    }

    public static string? get_os_logo (GVirConfig.Domain config) {
        string? id = get_metadata_property (config, "osinfo-id");
        string distro = GENERIC_OS_LOGO;

        if (id == null || id == "")
            return null;

        Osinfo.Db db = Virt.OsinfoDb.get_default ();
        Osinfo.Os os = db.get_os (id);

        if (os != null)
            distro = os.get_distro () ?? distro;
        else
            warning ("Cannot find os with id: '%s'", id);

        string logo_path = "/org/gnome/Boxes/%s.svg".printf (distro);

        try {
            GLib.resources_lookup_data (logo_path, GLib.ResourceLookupFlags.NONE);
        } catch (GLib.Error error) {
            logo_path = "/org/gnome/Boxes/%s.svg".printf (GENERIC_OS_LOGO);
        }

        return logo_path;
    }

    public static void set_metadata (GVirConfig.Domain config, string metadata) {
        try {
            config.set_custom_xml (metadata, "gnome", BOXES_XMLNS);
        } catch (GLib.Error error) {
            warning ("Failed to store Boxes metadata: %s", error.message);
        }
    }

    public static void add_metadata (GVirConfig.Domain config, string[] metadata) {
        var xml = new StringBuilder ();
        for (int i = 0; i < metadata.length; i += 2) {
            xml.append (GLib.Markup.printf_escaped ("<%s>%s</%s>", metadata[i], metadata[i+1], metadata[i]));
        }

        string inner_xml = xml.str;
        string? full = get_metadata (config);
        if (full == null || full == "") {
            set_metadata (config, "<boxes>" + inner_xml + "</boxes>");
            return;
        }

        set_metadata (config, full.replace ("</boxes>", inner_xml + "</boxes>"));
    }

    public static string? get_metadata_property (GVirConfig.Domain config, string key) {
        string? metadata = get_metadata (config);
        if (metadata == null)
            return null;

        Xml.Doc* doc = Xml.Parser.parse_memory (metadata, metadata.length);
        Xml.Node *root = doc->get_root_element ();

        for (Xml.Node* child = root->children; child != null; child = child->next) {
            string name = (string) child->name;

            if (name == key) {
                return child->get_content ();
            }
        }

        return null;
    }
}
