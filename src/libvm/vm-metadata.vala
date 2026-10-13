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
    private weak Virt.Machine machine;

   /* This is an opaque XML namespace identifier persisted in the libvirt
      domain XML of every existing box, not a browsable URL. Changing it
      orphans the metadata of all boxes created by previous versions.
      TODO: migrate users to useboxes.org domain.
    */
    public const string BOXES_XMLNS = "https://gnomeboxes.org/xmlns";
    public const string GENERIC_OS_LOGO = "generic";

    private HashTable<string, string> properties;

    public MachineMetadata (Virt.Machine machine) {
        this.machine = machine;

        properties = new HashTable<string, string> (str_hash, str_equal);
        parse_metadata ();
    }

    public static void set_initial_metadata (GVirConfig.Domain config, string[] metadata) {
        var xml = new StringBuilder ("<boxes>");
        for (int i = 0; i < metadata.length; i += 2) {
            xml.append (Markup.printf_escaped ("<%s>%s</%s>", metadata[i], metadata[i+1], metadata[i]));
        }
        xml.append ("</boxes>");

        try {
            config.set_custom_xml (xml.str, "gnome", BOXES_XMLNS);
        } catch (GLib.Error error) {
            warning ("Failed to store Boxes metadata: %s", error.message);
        }
    }

    private void parse_metadata () {
        try {
            var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            string? xml = config.get_custom_xml (BOXES_XMLNS);
            if (xml == null)
                return;

            var regex = new Regex ("<([^>]+)>([^<]*)</\\1>");
            MatchInfo match;
            regex.match (xml, 0, out match);
            while (match.matches ()) {
                properties.set (match.fetch (1), match.fetch (2));
                match.next ();
            }
        } catch (RegexError e) {
            warning ("Failed to parse metadata: %s", e.message);
        } catch (GLib.Error error) {
            warning ("Failed to get domain config: %s", error.message);
        }
    }

    public string? get_metadata_property (string key) {
        return properties.get (key);
    }

    public void set_metadata_property (string key, string value) {
        properties.set (key, value);
        save ();
    }

    public void add (string[] metadata) {
        for (int i = 0; i < metadata.length; i += 2) {
            properties.set (metadata[i], metadata[i+1]);
        }
        save ();
    }

    public string to_string () {
        var xml = new StringBuilder ("<boxes>");
        properties.foreach ((key, value) => {
            xml.append (Markup.printf_escaped ("<%s>%s</%s>", key, value, key));
        });
        xml.append ("</boxes>");
        return xml.str;
    }

    public void save () {
        try {
            var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.set_custom_xml (to_string (), "gnome", BOXES_XMLNS);
            machine.domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to store Boxes metadata: %s", error.message);
        }
    }

    public string? get_os_logo () {
        string? id = get_metadata_property ("osinfo-id");
        string? logo_file = get_metadata_property ("vendor");

        if (logo_file == null || logo_file == "") {
            /* If the "vendor" metadata property is not set, we try to derive a logo from the Osinfo OS id. */
            Osinfo.Db db = Virt.OsinfoDb.get_default ();
            Osinfo.Os os = db.get_os (id);

            if (logo_file_exists (os.short_id))
                logo_file = os.short_id;
            else if (logo_file_exists (os.distro))
                logo_file = os.distro;
            else
                logo_file = GENERIC_OS_LOGO;
        }

        return "/org/gnome/Boxes/%s.svg".printf (logo_file);
    }

    public static bool logo_file_exists (string? filename) {
        try {
            string path = "/org/gnome/Boxes/%s.svg".printf (filename);
            GLib.resources_lookup_data (path, GLib.ResourceLookupFlags.NONE);

            return true;
        } catch (GLib.Error error) {
            debug (error.message);
        }

        return false;
    }
}
