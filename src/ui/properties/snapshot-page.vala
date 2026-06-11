/* snapshot-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/snapshot-page.ui")]
public class UI.SnapshotPage : UI.BasePropertiesPage {
    private Virt.Snapshot machine_snapshot;

    [GtkChild]
    private unowned Adw.PreferencesPage prefs_page;
    [GtkChild]
    private unowned Adw.EntryRow name_row;
    [GtkChild]
    private unowned Adw.ButtonRow revert_button;

    public signal void snapshot_deleted (Virt.Snapshot snapshot);

    public SnapshotPage (Virt.Snapshot snapshot) {
        machine_snapshot = snapshot;

        update_title ();
        banner.revealed = false;
    }

    private void update_title () {
        title = machine_snapshot.title;
        name_row.text = machine_snapshot.title;

        if (machine_snapshot.description != null)
            prefs_page.description = machine_snapshot.default_title;
    }

    [GtkCallback]
    private async void revert_to_snapshot () {
        try {
            yield machine_snapshot.revert_to_snapshot ();
            revert_button.sensitive = false;
        } catch (GLib.Error error) {
            warning ("Failed to revert to snapshot %s", error.message);
            // TODO: propagate this to the toast overlay on the SnapshotsPage
        }
    }

    [GtkCallback]
    private void on_rename_entry_apply_cb () {
        string new_name = name_row.get_text ();

        machine_snapshot.rename (new_name);

        update_title ();
    }

    [GtkCallback]
    private void delete_snapshot () {
        snapshot_deleted (machine_snapshot);

        var navigation = get_ancestor (typeof (Adw.NavigationView)) as Adw.NavigationView;
        navigation.pop ();
    }

    public override void setup_page () {}
}
