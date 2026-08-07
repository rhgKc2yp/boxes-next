/* general-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/general-page.ui")]
public class UI.MachineGeneralPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned Adw.EntryRow name_row;
    [GtkChild]
    private unowned Adw.ActionRow creation_date_row;
    [GtkChild]
    private unowned Gtk.Label creation_date_label;
    [GtkChild]
    private unowned Adw.ActionRow os_row;
    [GtkChild]
    private unowned Gtk.Label os_name_label;
    [GtkChild]
    private unowned Adw.SwitchRow clipboard_share_row;

    public override void setup_page () {
        name_row.text = machine.info.title;
        name_row.bind_property ("text", machine.info, "title", GLib.BindingFlags.DEFAULT);

        string creation_date = machine.info.get_metadata_property ("creation-date");
        creation_date_row.visible = (creation_date != null) || (creation_date != "");
        GLib.DateTime date = new GLib.DateTime.from_unix_utc (int64.parse (creation_date));
        creation_date_label.label = date.format ("%c");

        string os_id = machine.info.get_metadata_property ("osinfo-id");
        Osinfo.Db osinfo_db = Virt.OsinfoDb.get_default ();
        Osinfo.Os os = osinfo_db.get_os (os_id);
        os_row.visible = os != null;
        os_name_label.label = os.name.replace (" Unknown", "");

        machine.info.bind_property ("share-clipboard",
            clipboard_share_row, "active",
            GLib.BindingFlags.SYNC_CREATE | GLib.BindingFlags.BIDIRECTIONAL);
    }
}
