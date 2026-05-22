/* vm-snapshots.vala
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

public class Virt.Snapshots: GLib.Object {
    private weak Virt.Machine machine;

    public GLib.ListStore model;

    public Snapshots (Virt.Machine machine) {
        this.machine = machine;

        model = new GLib.ListStore (typeof (Virt.Snapshot));
    }

    public async bool fetch_snapshots () {
        model.remove_all ();
        GLib.List<GVir.DomainSnapshot>? snapshots_list = null;

        try {
            yield machine.domain.fetch_snapshots_async (GVir.DomainSnapshotListFlags.ALL,
                                                        null); // FIXME: cancellable
            snapshots_list = machine.domain.get_snapshots ();
        } catch (GLib.Error error) {
            warning ("Failed to fetch VM snapshots: %s", error.message);

            return false;
        }

        snapshots_list.foreach ((item) => { add_snapshot (item); });

        return true;
    }

    private void add_snapshot (GVir.DomainSnapshot domain_snapshot) {
        var machine_snapshot = new Virt.Snapshot (domain_snapshot);

        machine_snapshot.updated.connect (on_machine_snapshot_updated_cb);
        model.insert_sorted (machine_snapshot, compare_snapshots);
    }

    private async void on_machine_snapshot_updated_cb () {
        yield fetch_snapshots ();
    }

    public async void create_snapshot (string? description = null) throws GLib.Error {
        var config = new GVirConfig.DomainSnapshot ();

        if (description != null)
            config.set_description (description);

        var now = new DateTime.now_local ().to_unix ();
        config.set_name (@"$now");

        GVir.DomainSnapshot domain_snapshot =
            yield machine.domain.create_snapshot_async (config, 0, null); // FIXME: cancellable

        add_snapshot (domain_snapshot);
    }

    private static int compare_snapshots (GLib.Object a, GLib.Object b) {
        var snapshot_a = a as Virt.Snapshot;
        var snapshot_b = b as Virt.Snapshot;

        if (snapshot_a == null || snapshot_b == null)
            return 0;
        if (snapshot_a.creation_time < snapshot_b.creation_time)
            return 1;
        return -1;
    }
}

public class Virt.Snapshot: GLib.Object {
    private GVir.DomainSnapshot domain_snapshot;

    public string title {
        owned get {
            var desc = description;
            if (desc != null)
                return desc;

            return default_title;
        }
    }

    public string default_title {
        owned get {
            var datetime = new GLib.DateTime.from_unix_local (creation_time);
            return datetime.format (_("Snapshot taken on %x at %X"));
        }
    }

    public string? description {
        owned get {
            try {
                unowned string? raw = domain_snapshot.get_config (0).get_description ();
                if (raw == null)
                    return null;

                /* Libvirt XML is not guaranteed to be valid UTF-8 while GTK requires it. */
                return raw.make_valid ();
            } catch (GLib.Error error) {
                warning ("Failed to get snapshot description: %s", error.message);
            }

            return null;
        }
    }

    public bool is_current {
        get {
            try {
                return domain_snapshot.get_is_current (0, null); // FIXME handle non-success cases
            } catch (GLib.Error error) {
                warning ("Failed to determine whether snapshot is current: %s", error.message);
            }

            return false;
        }
    }

    public long creation_time {
        get {
            try {
                return domain_snapshot.get_config (0).get_creation_time ();
            } catch (GLib.Error error) {
                warning ("Failed to get snapshot creation time: %s", error.message);

                return 0;
            }
        }
    }

    public signal void updated ();

    public Snapshot (GVir.DomainSnapshot domain_snapshot) {
        this.domain_snapshot = domain_snapshot;
    }

    public async void revert_to_snapshot () throws GLib.Error {
        yield domain_snapshot.revert_to_async (0, null);
    }

    public async void destroy () throws GLib.Error {
        yield domain_snapshot.delete_async (GVir.DomainSnapshotDeleteFlags.CHILDREN, null); // FIXME: cancellable

        updated ();
    }

    public void rename (string name) {
        try {
            var config = domain_snapshot.get_config (0);
            config.set_description (name);

            domain_snapshot.set_config (config);

            updated ();
        } catch (GLib.Error error) {
            warning ("Failed to rename snapshot: %s", error.message);
        }
    }
}
