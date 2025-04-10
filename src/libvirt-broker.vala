/* libvirt-broker.vala
 *
 * Copyright 2025 Felipe Borges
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
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * Manages our connection with the Libvirt daemon
 *
 * //Virt.Broker// establishes a connection with the
 * [[https://libvirt.org/uri.html|Libvirt user-session mode daemon]] using
 * {@link GVir.Connection}.
 *
 * It manages the {@link GLib.ListStore} list store which tracks the available
 * GNOME Boxes virtual machines.
 *
 * It uses {@link GVir.Connection.fetch_domains_async} to obtain the correspondent
 * {@link GVir.Domain} objects to each virtual machine.
 *
 * @see GVir.Connection
 * @see GLib.ListStore
 *
 */
public class Virt.Broker: GLib.Object {
    /** A list store of {@link Virt.Machine} objects. */
    public GLib.ListStore model;

    private GVir.Connection connection;

    private Virt.VMCreator? current_vm_creation;

    public async void open_connection (GLib.Cancellable? cancellable) throws GLib.Error {
        connection = new GVir.Connection ("qemu:///session");

        yield connection.open_async (cancellable);
        yield connection.fetch_domains_async (cancellable);
        yield connection.fetch_storage_pools_async (cancellable);
        yield ensure_storage_pool ();

        model = new GLib.ListStore (typeof (Virt.Machine));
        GLib.List? domains = connection.get_domains ();

        domains.foreach ((domain) => { add_machine (domain as GVir.Domain); });
        connection.domain_added.connect (domain_added);
        connection.domain_removed.connect ((domain) => { remove_machine (domain as GVir.Domain); });
    }

    private Virt.Machine? add_machine (GVir.Domain domain) {
        var machine = new Virt.Machine (domain as GVir.Domain);

        bool is_duplicate = model.find_with_equal_func (machine, (a, b) => {
            var machine_a = a as Virt.Machine;
            var machine_b = b as Virt.Machine;

            return machine_a.name == machine_b.name;
        }, null);

        if (is_duplicate) {
            debug ("Duplicate. Machine with name '%s' already exists", machine.name);

            return null;
        }

        model.append (machine);
        return machine;
    }

    private void domain_added (GVir.Domain domain) {
        Virt.Machine? machine = add_machine (domain);
        if (machine == null)
            return;

        post_install_setup (machine);
    }

    private void post_install_setup (Virt.Machine machine) {
        machine.title = current_vm_creation.title;
    }

    private void remove_machine (GVir.Domain domain) {
        foreach_machine ((machine, position) => {
            if (machine.name == domain.get_name ())
                model.remove (position);
        });
    }

    public Virt.Machine? get_machine_by_name (string name) {
        Virt.Machine? found_machine = null;
        foreach_machine ((machine) => {
            if (machine.name == name) {
                found_machine = machine;
                return;
            }
        });

        return found_machine;
    }

    public async void create_vm (Virt.VMCreator vm_creator) throws GLib.Error {
        this.current_vm_creation = vm_creator;

        vm_creator.domain_name = get_vm_name ();

        if (vm_creator.source_media.is_installer_media) {
            yield create_volume ();
        }

        GVirConfig.Domain config = yield vm_creator.create ();
        connection.create_domain (config);
    }

    private string get_vm_name () {
        string base_name = current_vm_creation.title.replace (" ", "-");
        string domain_name = base_name;

        for (int i = 2; get_machine_by_name (domain_name) != null; i++) {
            domain_name = "%s-%d".printf (base_name, i);
        }

        return domain_name;
    }

    private delegate void MachineForeachFunc (Virt.Machine machine, uint position);
    private void foreach_machine (MachineForeachFunc foreach_func) {
        for (int idx = 0; idx < model.get_n_items (); idx++) {
            Virt.Machine machine = model.get_item (idx) as Virt.Machine;

            foreach_func (machine, idx);
        }
    }

    public Virt.Resources get_host_resources () {
        var resources = new Virt.Resources ();
        try {
            GVir.NodeInfo? node = connection.get_node_info ();
            if (node != null) {
                resources.memory = node.memory;
            }

            GVir.StoragePool pool = get_storage_pool ();
            GVir.StoragePoolInfo pool_info = pool.get_info ();

            resources.available_disk_space = pool_info.available;
        } catch (GLib.Error error) {
            critical (error.message);
        }

        return resources;
    }

    public GVir.StorageVol? get_storage_volume (string domain_name) {
        GVir.StoragePool? pool = get_storage_pool ();
        if (pool == null)
            return null;

        return pool.get_volume (domain_name);
    }

    public string get_storage_pool_path (string? filename = null) {
        return Path.build_filename (Environment.get_user_data_dir (), "gnome-boxes",
                                    "images", filename);
    }

    private GVir.StoragePool? get_storage_pool () {
        return connection.find_storage_pool_by_name ("gnome-boxes");
    }

    private async void create_volume () {
        var volume = new GVirConfig.StorageVol ();
        volume.set_name (current_vm_creation.domain_name);
        volume.set_capacity (current_vm_creation.disk_size);

        var target = new GVirConfig.StorageVolTarget ();
        target.set_format ("qcow2");
        target.set_compat ("1.1");

        target.set_permissions (get_storage_permissions ());
        volume.set_target (target);

        try {
            yield ensure_storage_pool ();
            GVir.StoragePool? pool = get_storage_pool ();

            pool.create_volume (volume);
        } catch (GLib.Error error) {
            critical ("Failed to create volume: %s", error.message);
        }
    }

    public async void delete_storage_volume (string domain_name) {
        var pool = get_storage_pool ();
        GVir.StorageVol? volume = pool.get_volume (domain_name);

        if (volume == null)
            return;

        try {
            volume.delete (0);
        } catch (GLib.Error error) {
            warning ("Failed to delete storage volune: %s", error.message);
        }
    }

    private async GVir.StoragePool create_storage_pool () throws GLib.Error {
        string pool_path = get_storage_pool_path ();

        var pool_config = new GVirConfig.StoragePool ();
        pool_config.set_pool_type (GVirConfig.StoragePoolType.DIR);
        pool_config.set_name ("gnome-boxes");

        var source = new GVirConfig.StoragePoolSource ();
        source.set_directory (pool_path);
        pool_config.set_source (source);

        var target = new GVirConfig.StoragePoolTarget ();
        target.set_path (pool_path);
        target.set_permissions (get_storage_permissions ());
        pool_config.set_target (target);

        GVir.StoragePool pool = connection.create_storage_pool (pool_config, 0);

        yield pool.build_async (0, null);

        return pool;
    }

    private async void ensure_storage_pool () throws GLib.Error {
        GVir.StoragePool? pool = get_storage_pool ();
        if (pool == null) {
            try {
                pool = yield create_storage_pool ();
            } catch (GLib.Error error) {
                warning ("Failed to create storage pool: %s", error.message);

                return;
            }
        }

        try {
            if (pool.get_info ().state == GVir.StoragePoolState.INACTIVE)
                yield pool.start_async (0, null);
        } catch (GLib.Error error) {
            warning ("Failed to get storage pool info: %s", error.message);
        }

        yield pool.refresh_async (null);
        pool.set_autostart (true);
    }

    private GVirConfig.StoragePermissions get_storage_permissions () {
        var permissions = new GVirConfig.StoragePermissions ();
        permissions.set_owner ((uint) Posix.getuid ());
        permissions.set_group ((uint) Posix.getgid ());
        permissions.set_mode (744);

        return permissions;
    }
}

public class Virt.Resources {
    public uint64 memory;
    public uint64 available_disk_space;
}
