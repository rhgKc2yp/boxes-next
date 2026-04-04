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
 * //Virt.Machine// is the most important class in Boxes. It holds a reference
 * to the respective Libvirt domain ({@link GVir.Domain}) of this virtual machine and
 * to its QEMU DBus display connection ({@link GLib.DBusConnection}). It handles the
 * most important VM operations, such as start/stop/delete.
 *
 * A Virt.Machine object is created from a Libvirt virtual machine domain
 * configuration (GVir.Domain).
 *
 * The Boxes Virt.Machine objects collection (see {@link Boxes.Collection}) is
 * populated with existing Libvirt virtual machines by {@link Virt.Broker.open_connection}.
 *
 * New Virt.Machine objects are also created by {@link Virt.MachineCreator},
 * which creates a brand-new {@link GVir.Domain} from a {@link Virt.SourceMedia}
 * and adds it to the Virt broker.
 *
 * See also [[https://libvirt.org/formatdomain.html]]
 *
 * @see GVir.Domain
 * @see GLib.DBusConnection
 * @see Boxes.Collection
 * @see Virt.Broker
 * @see Virt.MachineCreator
 * @see Virt.SourceMedia
 */
public class Virt.Machine: GLib.Object {
    private GVir.Domain domain;

    /** This object interfaces with GVirConfig.Domain. */
    public Virt.VMConfigurator config;

    private string? _logo_resource;
    public string logo {
        get {
            _logo_resource = config.get_os_logo ();
            return _logo_resource;
        }
    }

    private GVir.DomainState domain_state { get; private set; default = GVir.DomainState.NONE; }
    public string state { get; private set; default = _("Powered Off"); }
    public bool is_running { get; private set; }

    public bool is_internal {
        get {
            return disk != null && disk.is_internal;
        }
    }

    public bool is_installing {
        get {
            return config.get_metadata_property ("installation-state") == "installing";
        }
    }

    /** The [[https://www.qemu.org/docs/master/interop/dbus-display.html|QEMU DBus Display]] display connection for this VM. */
    public GLib.DBusConnection connection { private set; get; }

    private string _title;
    public string title {
        get {
            _title = config.get_machine_title ();
            return _title;
        }

        set {
            config.update_machine_title (value);
            notify_property ("title");
        }
    }

    public string name {
        get {
            return domain.get_name ();
        }
    }

    public double ram_memory {
        get {
            return config.get_ram () * Osinfo.KIBIBYTES;
        }

        set {
            config.set_ram (value);
        }
    }

    public int spice_port {
        get {
            return config.get_spice_agent_port ();
        }
    }

    public Virt.MachineDisk? disk;

    private Virt.SpiceAgent? spice_agent;

    public signal void stopped ();

    public Machine (GVir.Domain domain) {
        this.domain = domain;
        domain.started.connect (update_domain_state);
        domain.stopped.connect (on_machine_stopped_cb);

        config = new Virt.VMConfigurator (domain);
        disk = Boxes.libvirt_broker.storage_manager.get_machine_disk (domain);
    }

    /**
     * Starts the virtual machine and creates the {@link GLib.DBusConnection} connection
     * for {@link Mks.Session}.
     *
     * The dbus display sock address is resolved at runtime, therefore we need
     * to start the guest first.
     */
    public async void open_display () throws Boxes.MachineError {
        try {
            GVirConfig.DomainGraphics device = config.get_display_device ();
            if (device is GVirConfig.DomainGraphicsSpice) {
                config.migrate_from_spice ();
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
            string sock_address = config.get_dbus_graphics_sock_address ();
            acquire_dbus_connection (sock_address);
        } catch (Boxes.VMConfiguratorError error) {
        } catch (Boxes.MachineError error) {
            throw new Boxes.MachineError.OPEN_DISPLAY (error.message);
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

    public async void start () throws Boxes.MachineError {
        /* Startup check list */

        // The VM won't start if the backing file for the cdrom device is missing.
        string? bootable_image_path = config.get_cdrom_device_path ();
        if (bootable_image_path != null) {
            if (!GLib.FileUtils.test (bootable_image_path, FileTest.EXISTS))
                config.eject_cdrom ();
        }

        var flags = GVir.DomainStartFlags.FORCE_BOOT | GVir.DomainStartFlags.AUTODESTROY;
        try {
            yield this.domain.start_async (flags, null);
        } catch (GLib.Error error) {
            throw new Boxes.MachineError.START_DOMAIN (error.message);
        }

        try {
            spice_agent = new Virt.SpiceAgent (this);
            spice_agent.connect_it ();
        } catch (Boxes.MachineError error) {
            warning ("Failed to connect SPICE agent: %s", error.message);
        }
    }

    public signal void deleted ();
    public async void delete () throws GLib.Error {
        try {
            if (is_running)
                domain.stop (0);

            stopped ();
        } catch (GLib.Error error) {
            /* No warning cause this can easily fail for legitimate reasons (already stopped, for example) */
            debug (error.message);
        }

        /* This will only delete disks created by Boxes. */
        domain.delete (GVir.DomainDeleteFlags.SAVED_STATE |
                       GVir.DomainDeleteFlags.SNAPSHOTS_METADATA |
                       GVir.DomainDeleteFlags.REMOVE_NVRAM);

        deleted ();
        base.dispose ();
    }

    public async void export (string destination_path) throws GLib.Error {
        var source = GLib.File.new_for_path (disk.get_path ());
        var destination = GLib.File.new_for_path (destination_path);

        int64 current_bytes = 0;
        int64 total_bytes = 0;
        var timeout_id = GLib.Timeout.add_seconds (1, () => {
            print ("Export progress: %s / %s bytes\n",
                   current_bytes.to_string (), total_bytes.to_string ());
            return GLib.Source.CONTINUE;
        });

        yield source.copy_async (destination, GLib.FileCopyFlags.OVERWRITE,
                                 GLib.Priority.DEFAULT, null,
                                 (current, total) => {
            current_bytes = current;
            total_bytes = total;
        });

        GLib.Source.remove (timeout_id);
    }

    public void force_shutdown () {
        debug ("Force shutdown '%s'", this.title);
        stopped ();

        try {
            this.domain.stop (0);
        } catch (GLib.Error error) {
            warning ("Failed to shutdown '%s': %s", this.title, error.message );
        }
    }

    private void update_domain_state () {
        try {
            domain_state = domain.get_info ().state;

            is_running = !(domain_state == GVir.DomainState.SHUTOFF || domain_state == GVir.DomainState.NONE);
            if (is_running)
                state = _("Running");
            else
                state = _("Powered Off");

            debug ("'%s' machine state changed to: %s", name, state);
        } catch (GLib.Error error) {
            warning ("Failed to get domain information: '%s'", this.title);
        }
    }

    private void on_machine_stopped_cb () {
        update_domain_state ();

        if (spice_agent != null)
            spice_agent.disconnect_it ();

        config.finish_installation ();

        stopped ();
    }
}

public class Virt.MachineDisk : GLib.Object {
    private GVir.StorageVol volume;
    public bool is_internal { get; private set; }

    public string get_path () throws GLib.Error {
        return volume.get_path ();
    }

    public double get_capacity () throws GLib.Error {
        GVir.StorageVolInfo info = volume.get_info ();

        return (double) info.capacity;
    }

    public void set_capacity (double value) throws GLib.Error {
        volume.resize ((uint64) value, GVir.StorageVolResizeFlags.SHRINK);
    }

    public MachineDisk (GVir.StorageVol volume, bool is_internal) {
        this.volume = volume;
        this.is_internal = is_internal;
    }
}

public errordomain Boxes.MachineError {
    OPEN_DISPLAY,
    START_DOMAIN,
    START_SPICE_AGENT,
}
