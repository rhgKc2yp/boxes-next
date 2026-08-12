/* libvirt-broker.vala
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
 * Manages our connection with the Libvirt daemon. Creates and deletes virtual machines.
 *
 * The broker is a process-wide singleton; use {@link Virt.Broker.get_default}.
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
    private static Virt.Broker? instance;

    private Broker () {
    }

    public static Virt.Broker get_default () {
        if (instance == null)
            instance = new Broker ();
        return instance;
    }

    /** A list store of {@link Virt.Machine} objects. */
    public GLib.ListStore model;

    private GVir.Connection connection;

    public Virt.Storage storage_manager;

    public Virt.Resources host_resources;

    private GLib.GenericSet<uint> used_cids = new GLib.GenericSet<uint> (direct_hash, direct_equal);

    private GLib.HashTable<uint, GenericArray<uint>> forwarded_ports =
        new GLib.HashTable<uint, GenericArray<uint>> (direct_hash, direct_equal);

    /**
     * Connects to the Libvirt daemon and fetches the available virtual machines.
     */
    public async void open_connection (GLib.Cancellable? cancellable) throws GLib.Error {
        connection = new GVir.Connection ("qemu:///session");

        yield connection.open_async (cancellable);
        yield connection.fetch_domains_async (cancellable);

        storage_manager = new Virt.Storage (connection);
        yield storage_manager.ensure_storage_pool (cancellable);

        model = new GLib.ListStore (typeof (Virt.Machine));
        GLib.List<GVir.Domain> domains = connection.get_domains ();

        foreach (GVir.Domain domain in domains) {
            add_machine (domain);
        }
        connection.domain_added.connect ((domain) => add_machine (domain as GVir.Domain));
        connection.domain_removed.connect ((domain) => { remove_machine (domain as GVir.Domain); });

        /* Gather host resources in a non-blocking way. This can be slow. */
        get_host_resources.begin ((obj, res) => { get_host_resources.end (res); });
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

        try {
            uint cid = machine.info.get_vsock_device_address ();
            if (cid > 0)
                used_cids.add (cid);
        } catch (GLib.Error error) {
            debug ("Machine '%s' does not have a vsock device", machine.name);
        }

        model.append (machine);
        load_forward_ports_for_machine (machine);

        return machine;
    }

    private uint get_free_cid_address () {
        uint candidate_cid = 3;
        while (used_cids.contains (candidate_cid)) {
            candidate_cid++;
        }

        used_cids.add (candidate_cid);
        return candidate_cid;
    }

    private void load_forward_ports_for_machine (Virt.Machine machine) {
        try {
            var ports = machine.editor.get_port_forwarding ();
            foreach (var port in ports) {
                unowned GenericArray<uint>? existing_ports = forwarded_ports.lookup (port.vm_port);

                if (existing_ports == null) {
                    var new_array = new GenericArray<uint> ();
                    new_array.add (port.host_port);
                    forwarded_ports.insert (port.vm_port, new_array);
                } else {
                    existing_ports.add (port.host_port);
                }
            }
        } catch (GLib.Error error) {
            debug ("Failed to load port forwarding for %s: %s", machine.name, error.message);
        }
    }

    public void update_forwarded_ports () {
        forwarded_ports.remove_all ();

        foreach_machine ((machine, position) => {
            load_forward_ports_for_machine (machine);
        });
    }

    public uint get_available_forward (uint vm_port, uint tentative_port = 0) {
        tentative_port = tentative_port == 0 ? get_tentative_host_port (vm_port) : tentative_port;

        unowned GenericArray<uint>? used_ports = forwarded_ports.lookup (vm_port);
        if (used_ports == null)
            return tentative_port;

        for (int i = 0; i < used_ports.length; i++) {
            if (used_ports[i] == tentative_port)
                return get_available_forward (vm_port, tentative_port + 1);
        }

        return tentative_port;
    }

    private uint get_tentative_host_port (uint vm_port) {
        if (vm_port < 1000) {
            uint mirror_port = uint.parse (@"$(vm_port)$(vm_port)");
            return mirror_port;
        }

        uint offset_port = 10000 + vm_port;
        if (offset_port > 65535)
            return 10000;

        return offset_port;
    }

    private void remove_machine (GVir.Domain domain) {
        string domain_name = domain.get_name ();

        foreach_machine ((machine, position) => {
            if (machine.name == domain_name) {
                model.remove (position);
                try {
                    storage_manager.delete_volume (machine.storage.volume_name);
                } catch (GLib.Error error) {
                    warning ("Failed to delete storage volume of '%s': %s", domain_name, error.message);
                }
            }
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

    /**
     * Takes a reference to the {@link Virt.MachineCreator} and calls {@link MachineCreator.create}
     *
     * The reference to the {@link MachineCreator} is needed for the
     * {@link Virt.Broker.post_install_setup} tasks.
     */
    public async void create_vm (Virt.MachineCreator vm_creator) throws Virt.VMCreationError {
        GVir.StorageVol? volume = null;

        try {
            string disk_path = vm_creator.source_media.get_path ();

            if (vm_creator.source_media.is_installer_media) {
                volume = storage_manager.create_volume (vm_creator.domain_name, (uint64)vm_creator.disk_size);
            } else {
                yield storage_manager.ensure_external_storage_pool (disk_path, null); // FIXME: cancellable
            }
        } catch (GLib.Error error) {
            throw new Virt.VMCreationError.FAILED_TO_CREATE_STORAGE_VOLUME (error.message);
        }

        GVirConfig.Domain config = yield vm_creator.create_domain_config ();
        try {
            vm_creator.add_vsock_device (get_free_cid_address ());
        } catch (GLib.Error error) {
            debug ("Failed to add vsock device: %s", error.message);
        }

        try {
            connection.create_domain (config);
        } catch (GLib.Error error) {
            try {
                /* Let's cleanup the volume we created for a internal VM */
                if (volume != null)
                    volume.delete (0);
            } catch (GLib.Error error) {
                warning ("Failed to delete volume for failed config: %s", error.message);
            }

            throw new Virt.VMCreationError.FAILED_TO_CREATE_DOMAIN (error.message);
        }
    }

    /**
     * Sanitizes a string to be safe for use in D-Bus addresses.
     *
     * D-Bus addresses used by QEMU can only contain ASCII alphanumeric
     * characters, hyphens, and underscores. Invalid characters (including
     * non-ASCII UTF-8 sequences) are replaced with hyphens.
     */
    private string sanitize_for_dbus (string input) {
        string sanitized = input.dup ();
        sanitized.canon ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_", '-');
        return sanitized;
    }

    public string create_unique_domain_name (string domain_name_candidate, uint conflict = 0) {
        string sanitized = sanitize_for_dbus (domain_name_candidate);

        string domain_name = sanitized;
        if (conflict > 0)
            domain_name = @"$(sanitized)-$(conflict)";

        for (int idx = 0; idx < model.get_n_items (); idx++) {
            Virt.Machine machine = model.get_item (idx) as Virt.Machine;

            if (machine.name == domain_name)
                return create_unique_domain_name (domain_name_candidate, conflict += 1);
        }

        return domain_name;
    }

    public delegate void MachineForeachFunc (Virt.Machine machine, uint position);
    public void foreach_machine (MachineForeachFunc foreach_func) {
        for (int idx = 0; idx < model.get_n_items (); idx++) {
            Virt.Machine machine = model.get_item (idx) as Virt.Machine;

            foreach_func (machine, idx);
        }
    }

    private async void get_host_resources () {
        host_resources = new Virt.Resources ();
        try {
            GVir.NodeInfo? node = connection.get_node_info ();
            if (node != null) {
                host_resources.memory = node.memory;
            }

            host_resources.disk = storage_manager.get_available_storage_space ();

            GVirConfig.Capabilities capabilities = yield connection.get_capabilities_async (null); // FIXME: make cancellable
            GVirConfig.CapabilitiesCpu host_cpu = capabilities.get_host ().get_cpu ();
            GVirConfig.CapabilitiesCpuTopology topology = host_cpu.get_topology ();

            host_resources.cpus = topology.get_sockets () * topology.get_cores () * topology.get_threads ();
        } catch (GLib.Error error) {
            critical (error.message);
        }
    }

    public signal void connection_closed ();
    public void close_connection () {
        connection.connection_closed.connect (() => { connection_closed (); });
        connection.close ();

        connection = null;
        debug ("Closing connection with libvirt daemon");
    }

    public GLib.List<Virt.Machine> get_running_vms () {
        var list = new GLib.List<Virt.Machine> ();
        for (int idx = 0; idx < model.get_n_items (); idx++) {
            Virt.Machine machine = model.get_item (idx) as Virt.Machine;

            if (machine.info.is_running)
                list.append (machine);
        }

        return list;
    }
}

/**
 * The available memory and storage resources in the host system.
 */
public class Virt.Resources {
    public uint64 memory;
    public uint64 disk;
    public uint64 cpus;
}
