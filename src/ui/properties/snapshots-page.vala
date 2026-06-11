/* snapshots-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/snapshots-page.ui")]
public class UI.SnapshotsPage : Adw.NavigationPage {
    private Virt.Snapshots machine_snapshots;

    [GtkChild]
    private unowned Adw.ToastOverlay toast_overlay;

    [GtkChild]
    private unowned Adw.PreferencesGroup snapshots_group;

    public void set_machine (Virt.Machine machine) {
        this.machine_snapshots = machine.snapshots;

        snapshots_group.bind_model (machine_snapshots.model, create_snapshot_row);
        machine_snapshots.model.items_changed.connect (() => {
           snapshots_group.visible = machine_snapshots.model.get_n_items () > 0;
        });
        machine_snapshots.fetch_snapshots.begin ();
    }

    private Gtk.Widget create_snapshot_row (GLib.Object item) {
        var row = new UI.SnapshotRow (item as Virt.Snapshot);

        row.snapshot_deleted.connect (on_snapshot_deleted_cb);

        return row;
    }

    [GtkCallback]
    private async void on_create_snapshot_button_clicked_cb () {
        try {
            yield machine_snapshots.create_snapshot ();
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (_("Failed to create snapshot: %s").printf (error.message)));
        }
    }

    private async void on_snapshot_deleted_cb (UI.SnapshotRow row, Virt.Snapshot snapshot) {
        string toast_text = _("Deleted '%s'").printf (snapshot.title);
        var toast = new Adw.Toast (toast_text) {
            button_label = _("Undo"),
        };

        bool undone = false;
        row.visible = false;
        toast.button_clicked.connect (() => {
            row.visible = undone = true;
        });

        toast.dismissed.connect (() => {
            if (undone)
                return;

            snapshot.destroy.begin ((obj, result) => {
                try {
                    snapshot.destroy.end (result);
                } catch (GLib.Error error) {
                    toast_overlay.add_toast (new Adw.Toast (_("Failed to delete snapshot: %s").printf (error.message)));
                }
            });
        });

        toast_overlay.add_toast (toast);
    }
}

public class UI.SnapshotRow : Adw.ActionRow {
    private Virt.Snapshot machine_snapshot;

    public signal void snapshot_deleted (Virt.Snapshot snapshot);

    public SnapshotRow (Virt.Snapshot snapshot) {
        this.machine_snapshot = snapshot;
        use_markup = true;
        activatable = true;

        title = snapshot.title;

        add_prefix (new Gtk.Image () {
            icon_name = "view-pin-symbolic",
        });

        add_suffix (new Gtk.Image () {
            icon_name = "go-next-symbolic",
            valign = Gtk.Align.CENTER,
        });

        activated.connect (() => {
            var navigation = get_ancestor (typeof (Adw.NavigationView)) as Adw.NavigationView;
            var snapshot_page = new UI.SnapshotPage (machine_snapshot);

            snapshot_page.snapshot_deleted.connect (() => { snapshot_deleted (machine_snapshot); });

            navigation.push (snapshot_page);
        });
    }
}
