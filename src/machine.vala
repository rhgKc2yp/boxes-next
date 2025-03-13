/* machine.vala
 *
 * Copyright 2023 Felipe Borges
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
 * Represents a virtual machine. Manages lifecycle, libvirt configuration, and display connection
 *
 * //Libvirt.Machine// is the most important class in Boxes. It holds a reference
 * to the respective Libvirt domain ({@link GVir.Domain}) of this virtual machine and
 * to its QEMU DBus display connection ({@link GLib.DBusConnection}). It handles the
 * most important VM operations, such as start/stop/delete.
 *
 * A Libvirt.Machine object is created from a Libvirt virtual machine domain
 * configuration (GVir.Domain).
 *
 * The Boxes Libvirt.Machine objects collection (see {@link Boxes.Collection}) is
 * populated with existing Libvirt virtual machines by {@link Libvirt.Broker.open_connection}.
 *
 * New Libvirt.Machine objects are also created by {@link Libvirt.VMCreator},
 * which creates a brand-new {@link GVir.Domain} from a {@link Libvirt.SourceMedia}
 * and adds it to the Libvirt broker.
 *
 * See also [[https://libvirt.org/formatdomain.html]]
 *
 * @see GVir.Domain
 * @see GLib.DBusConnection
 * @see Boxes.Collection
 * @see Libvirt.Broker
 * @see Libvirt.VMCreator
 * @see Libvirt.SourceMedia
 */
public class Libvirt.Machine: GLib.Object {
    public GVir.Domain domain;
    private GVir.DomainState domain_state { get; private set; default = GVir.DomainState.NONE; }
    public string state { get; private set; default = "Powered Off"; }

    /** The [[https://www.qemu.org/docs/master/interop/dbus-display.html|QEMU DBus Display]] display connection for this VM. */
    public GLib.DBusConnection connection { private set; get; }

    public GVirConfig.Domain config;
    private string _title;
    public string title {
        get {
            _title = VMConfigurator.get_machine_title (this);
            return _title;
        }

        set {
            VMConfigurator.update_machine_title (this, value);
            notify_property ("title");
        }
    }

    public string name {
        get {
            return domain.get_name ();
        }
    }

    private GLib.Variant _variant_name;
    public GLib.Variant variant_name {
        get {
            _variant_name = new GLib.Variant ("s", name);

            return _variant_name;
        }
    }

    public signal void stopped ();

    public Machine (GVir.Domain domain) {
        this.domain = domain;
        domain.started.connect (update_domain_state);
        domain.stopped.connect (() => { update_domain_state (); stopped (); });

        try {
            this.config = this.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        } catch (GLib.Error error) {
            warning ("Failed to get domain config: %s", error.message);
        }
    }

    public delegate void OpenDisplayCallback (bool result, string? reason = null);
    public async void open_display () throws Boxes.MachineError {
        try {
            GVirConfig.DomainGraphics device = VMConfigurator.get_display_device (this);
            if (device is GVirConfig.DomainGraphicsSpice) {
                VMConfigurator.migrate_from_spice (this);
            }
        } catch (Boxes.VMConfiguratorError error) {
            throw new Boxes.MachineError.OPEN_DISPLAY ("Failed to migrate VM from SPICE display: %s", error.message);
        }

        /* Start the VM if it is shut off.
         *
         * The VM needs to be running to obtain the DBus display sock address. */
        update_domain_state ();
        if (domain_state == GVir.DomainState.SHUTOFF)
            yield this.start ();

        try {
            string sock_address = VMConfigurator.get_dbus_graphics_sock_address (this);
            acquire_dbus_connection (sock_address);
        } catch (Boxes.VMConfiguratorError error) {
        } catch (Boxes.MachineError error) {
            throw new Boxes.MachineError.OPEN_DISPLAY ("Failed to open VM display: %s", error.message);
        }
    }

    private void acquire_dbus_connection (string address) throws Boxes.MachineError {
        if (this.connection != null && !this.connection.closed) {
            return;
        }

        GLib.DBusConnectionFlags flags = GLib.DBusConnectionFlags.AUTHENTICATION_CLIENT |
                                         GLib.DBusConnectionFlags.MESSAGE_BUS_CONNECTION;
        string? reason = null;
        try {
            this.connection = new GLib.DBusConnection.for_address_sync (address, flags);
        } catch (GLib.Error error) {
            reason = "Failed to start DBus connection: " + error.message;
            throw new Boxes.MachineError.OPEN_DISPLAY (reason);
        }
    }

    private async void start () throws Boxes.MachineError {
        var flags = GVir.DomainStartFlags.FORCE_BOOT | GVir.DomainStartFlags.AUTODESTROY;
        try {
            yield this.domain.start_async (flags, null);
        } catch (GLib.Error error) {
            throw new Boxes.MachineError.START_DOMAIN (error.message);
        }
    }

    public signal void deleted ();
    public async void delete () throws GLib.Error {
        domain.delete (GVir.DomainDeleteFlags.SAVED_STATE |
                       GVir.DomainDeleteFlags.SNAPSHOTS_METADATA |
                       GVir.DomainDeleteFlags.REMOVE_NVRAM);
        deleted ();
    }

    public void force_shutdown () {
        debug ("Force shutdown '%s'", this.title);

        try {
            this.domain.stop (0);
        } catch (GLib.Error error) {
            warning ("Failed to shutdown '%s': %s", this.title, error.message );
        }
    }

    private void update_domain_state () {
        try {
            domain_state = domain.get_info ().state;
            if (domain_state == GVir.DomainState.SHUTOFF || domain_state == GVir.DomainState.NONE)
                state = "Powered Off";
            else
                state = "Running";
            debug ("'%s' machine state changed to: %s", name, state);
        } catch (GLib.Error error) {
            warning ("Failed to get domain information: '%s'", this.title);
        }
    }
}

public errordomain Boxes.MachineError {
    OPEN_DISPLAY,
    START_DOMAIN,
}
