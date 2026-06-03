/* os-row.vala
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
 * Shows the selected operating system name and its logo
 */
[GtkTemplate (ui = "/org/gnome/Boxes/creator/os-row.ui")]
public class UI.OsRow : Adw.ActionRow {
    public Osinfo.Os os { get; set; }

    [GtkChild]
    private unowned Gtk.Image logo;

    construct {
        activatable = true;
        notify["os"].connect (() => {
            title = os.name.replace (" Unknown", "");

            string logo_name = Virt.MachineMetadata.logo_file_exists (os.short_id) ? os.short_id :
                Virt.MachineMetadata.logo_file_exists (os.distro) ? os.distro : "generic";
            logo.resource = "/org/gnome/Boxes/%s.png".printf (logo_name);
        });

    }
}
