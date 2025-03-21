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

        GVirConfig.Domain config = yield vm_creator.create ();
        connection.create_domain (config);
    }

    private string get_vm_name () {
        var escaped_title = current_vm_creation.title.replace (" ", "-");
        Virt.Machine? machine = get_machine_by_name (escaped_title);
        if (machine == null)
            return escaped_title;

        string osinfo_short_id = current_vm_creation.os.get_short_id ();
        machine = get_machine_by_name (osinfo_short_id);
        if (machine == null)
            return osinfo_short_id;

        return "boxes-unknown"; // FIXME: disambiguate names
    }

    private delegate void MachineForeachFunc (Virt.Machine machine, uint position);
    private void foreach_machine (MachineForeachFunc foreach_func) {
        for (int idx = 0; idx < model.get_n_items (); idx++) {
            Virt.Machine machine = model.get_item (idx) as Virt.Machine;

            foreach_func (machine, idx);
        }
    }

    public GVir.NodeInfo? get_host_resources () {
        try {
            return connection.get_node_info ();
        } catch (GLib.Error error) {
            critical (error.message);
        }

        return null;
    }
}
