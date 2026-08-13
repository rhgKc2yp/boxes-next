/* machine.vala
 *
 * Copyright 2023 Red Hat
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
 * Represents a virtual machine. Manages lifecycle, libvirt configuration, and display connection
 *
 * //Virt.Machine// is the most important class in Boxes. It holds a reference
 * to the respective Libvirt domain ({@link GVir.Domain}) of this virtual machine and
 * to its QEMU DBus display connection ({@link GLib.DBusConnection}). It handles the
 * most important VM operations, such as start/stop/delete.
 *
 * A Virt.Machine object is created from a Libvirt virtual machine domain
 * ({@link GVir.Domain}). Use {@link Virt.MachineInfo} for read-only config
 * access and {@link Virt.MachineEditor} for persistent changes.
 *
 * The Boxes Virt.Machine objects collection (see {@link UI.CollectionPage}) is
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
 * @see UI.CollectionPage
 * @see Virt.Broker
 * @see Virt.MachineCreator
 * @see Virt.SourceMedia
 */
public class Virt.Machine: GLib.Object {
    public GVir.Domain domain;

    /** Configuration, runtime XML, and libvirt-reported domain state. */
    public Virt.MachineInfo info { get; construct set; }

    /** Persists changes to the inactive {@link GVirConfig.Domain}. */
    public Virt.MachineEditor editor;

    public Virt.MachineMetadata metadata;

    public Virt.MachineStorage? storage;

    public Virt.Snapshots snapshots;

    /** The [[https://www.qemu.org/docs/master/interop/dbus-display.html|QEMU DBus Display]] display connection for this VM. */
    public GLib.DBusConnection display_connection { private set; get; }

    public GLib.ListStore logs { get; private set; }

    public string name {
        get {
            return domain.get_name ();
        }
    }

    /** The guest agent responsible for host-guest communication. */
    private Virt.SpiceAgent? guest_agent;

    public bool agent_connected {
        get {
            return guest_agent != null && guest_agent.agent_connected;
        }
    }

    public signal void started ();
    public signal void stopped ();
    public signal void stop_requested ();
    public signal void deleted ();

    public Machine (GVir.Domain domain) {
        this.domain = domain;

        domain.started.connect (on_domain_started_cb);
        domain.started.connect (() => { this.started (); });
        domain.stopped.connect (on_domain_stopped_cb);

        info = new Virt.MachineInfo (this);
        editor = new Virt.MachineEditor (this);
        metadata = new Virt.MachineMetadata (this);
        snapshots = new Virt.Snapshots (this);

        Virt.Storage storage_manager = Virt.Broker.get_default ().storage_manager;
        storage = storage_manager.get_machine_storage (domain, info.get_volume_name ());

        info.refresh_domain_state ();
        logs = new GLib.ListStore (typeof (Gtk.StringObject));
    }

    /**
     * Starts the virtual machine and creates the {@link GLib.DBusConnection} connection
     * for {@link Mks.Session}.
     *
     * The dbus display sock address is resolved at runtime, therefore we need
     * to start the guest first.
     */
    public async void open_display () throws Virt.MachineError {
        /* Start the VM if it is shut off.
         *
         * The VM needs to be running to obtain the DBus display sock address. */
        info.refresh_domain_state ();
        if (info.domain_state == GVir.DomainState.SHUTOFF)
            yield this.start ();

        if (display_connection != null && !display_connection.closed) {
            return;
        }

        GLib.DBusConnectionFlags flags = GLib.DBusConnectionFlags.AUTHENTICATION_CLIENT |
                                         GLib.DBusConnectionFlags.MESSAGE_BUS_CONNECTION;
        try {
            string sock_address = info.get_dbus_graphics_sock_address ();
            display_connection = new GLib.DBusConnection.for_address_sync (sock_address, flags);
        } catch (Virt.MachineEditorError error) {
        } catch (GLib.Error error) {
            throw new Virt.MachineError.OPEN_DISPLAY (error.message);
        }
    }

    public async void start () throws Virt.MachineError {
        /* Startup check list */

        // The VM won't start if the backing file for the cdrom device is missing.
        string? bootable_image_path = info.get_cdrom_device_path ();
        if (bootable_image_path != null) {
            if (!GLib.FileUtils.test (bootable_image_path, FileTest.EXISTS))
                editor.eject_cdrom ();
        }

        var flags = GVir.DomainStartFlags.FORCE_BOOT | GVir.DomainStartFlags.AUTODESTROY;
        try {
            yield this.domain.start_async (flags, null);
        } catch (GLib.Error error) {
            throw new Virt.MachineError.START_DOMAIN (error.message);
        }

        try {
            guest_agent = new Virt.SpiceAgent (this);
            guest_agent.connect_it ();
            guest_agent.notify["agent-connected"].connect (() => {
                this.notify_property ("agent-connected");
            });
        } catch (Virt.MachineError error) {
            warning ("Failed to connect SPICE agent: %s", error.message);
        }

        metadata.set_metadata_property ("last-access", new DateTime.now_local ().to_unix ().to_string ());
    }


    public void force_shutdown () throws GLib.Error {
        debug ("Force shutdown '%s'", info.title);

        this.stop_requested ();

        this.domain.stop (GVir.DomainShutdownFlags.ACPI_POWER_BTN);
        domain.stopped.connect (() => { stopped (); });
    }

    public async void delete () throws GLib.Error {
        try {
            if (info.is_running)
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
        var destination = GLib.File.new_for_path (destination_path);

        int64 current_bytes = 0;
        int64 total_bytes = 0;
        var timeout_id = GLib.Timeout.add_seconds (1, () => {
            print ("Export progress: %s / %s bytes\n",
                   current_bytes.to_string (), total_bytes.to_string ());
            return GLib.Source.CONTINUE;
        });

        yield storage.file.copy_async (destination, GLib.FileCopyFlags.OVERWRITE,
                                       GLib.Priority.DEFAULT, null,
                                       (current, total) => {
            current_bytes = current;
            total_bytes = total;
        });

        GLib.Source.remove (timeout_id);
    }

    public async GLib.ListStore fetch_logs () throws GLib.Error {
        logs.remove_all ();

        string path = Path.build_filename (Environment.get_user_cache_dir (),
                                           "libvirt", "qemu", "log",
                                           name + ".log");

        GLib.File file = GLib.File.new_for_path (path);
        var file_stream = yield file.read_async (GLib.Priority.DEFAULT, null);
        var buffered_stream = new GLib.BufferedInputStream (file_stream);
        var data_stream = new GLib.DataInputStream (buffered_stream);

        string? line;
        while ((line = yield data_stream.read_line_async (GLib.Priority.DEFAULT, null)) != null) {
            if (line != "")
                logs.append (new Gtk.StringObject (line));
        }

        yield data_stream.close_async (GLib.Priority.DEFAULT, null);

        return logs;
    }

    public void transfer_files (GLib.List<string> uris) {
        if (guest_agent == null) {
            warning ("SPICE agent not available for file transfer");
            return;
        }

        guest_agent.transfer_files (uris);
    }

    public int compare (Virt.Machine other, string criteria, bool ascending = true) {
        int result;

        if (criteria == "title") {
             result = info.title.collate (other.info.title);

             return ascending ? result : -result;
        }

        string? this_machine = metadata.get_metadata_property (criteria);
        string? other_machine = other.metadata.get_metadata_property (criteria);

        int64 this_time = (this_machine != null) ? int64.parse (this_machine) : 0;
        int64 other_time = (other_machine != null) ? int64.parse (other_machine) : 0;

        result = (int) (other_time - this_time);

        return ascending ? result : -result;
    }

    private void on_domain_started_cb () {
        info.refresh_domain_state ();
    }

    private void on_domain_stopped_cb () {
        info.refresh_domain_state ();

        if (guest_agent != null)
            guest_agent.disconnect_it ();

        editor.finish_installation ();

        stopped ();
    }
}

public errordomain Virt.MachineError {
    OPEN_DISPLAY,
    START_DOMAIN,
    START_SPICE_AGENT,
}
