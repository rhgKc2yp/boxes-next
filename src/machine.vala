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
    private GVir.Domain domain;
    private GVir.DomainState domain_state {
        get {
            var state = GVir.DomainState.NONE;
            try {
                state = this.domain.get_info ().state;
            } catch (GLib.Error error) {
                warning ("Failed to get domain information: '%s'", this.title);
            }

            return state;
        }
    }

    /** The [[https://www.qemu.org/docs/master/interop/dbus-display.html|QEMU DBus Display]] display connection for this VM. */
    public GLib.DBusConnection connection { private set; get; }

    private GVirConfig.Domain config;
    public string title {
        get {
            return this.config.get_title () ?? this.domain.get_name ();
        }
    }

    public string name {
        get {
            return domain.get_name ();
        }
    }

    public signal void stopped ();

    public Machine (GVir.Domain domain) {
        this.domain = domain;

        this.domain.stopped.connect (() => { this.stopped (); });

        try {
            this.config = this.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        } catch (GLib.Error error) {
            warning ("Failed to get domain config: %s", error.message);
        }
    }

    public delegate void OpenDisplayCallback (bool result, string? reason = null);
    public async void open_display (owned OpenDisplayCallback callback) {
        if (this.get_supported_display () == null) {
            if (!this.migrate_from_spice ()) {
                callback (false, "Failed to migrate machine from SPICE");
                return;
            }
        }
        // Start the VM if it is shut off
        if (this.domain_state == GVir.DomainState.SHUTOFF) {
            yield this.start ();
        }

        string? sock_address = this.get_sock_address ();
        this.acquire_dbus_connection (sock_address, (owned)callback);
    }

    private void acquire_dbus_connection (string address, owned OpenDisplayCallback callback) {
        if (this.connection != null && !this.connection.closed) {
            callback (true);

            return;
        }

        GLib.DBusConnectionFlags flags = GLib.DBusConnectionFlags.AUTHENTICATION_CLIENT |
                                         GLib.DBusConnectionFlags.MESSAGE_BUS_CONNECTION;
        string? reason = null;
        try {
            this.connection = new GLib.DBusConnection.for_address_sync (address, flags);
        } catch (GLib.Error error) {
            reason = "Failed to start DBus connection: " + error.message;
        }

        callback (this.connection != null, reason);
    }

    private async void start () {
        var flags = GVir.DomainStartFlags.FORCE_BOOT | GVir.DomainStartFlags.AUTODESTROY;
        try {
            yield this.domain.start_async (flags, null);
        } catch (GLib.Error error) {
            critical ("Failed to start domain: %s", error.message);
        }
    }

    private GVirConfig.DomainGraphicsDBus? get_supported_display () {
        GLib.List<GVirConfig.DomainDevice>? devices = null;
        try {
            GVirConfig.Domain runtime_config = domain.get_config (GVir.DomainXMLFlags.NONE);
            devices = runtime_config.get_devices ();
        } catch (GLib.Error error) {
            critical ("Failed to load display config: %s", error.message);
        }

        foreach (var device in devices) {
            if (device is GVirConfig.DomainGraphicsDBus) {
                return device as GVirConfig.DomainGraphicsDBus;
            }
        }

        return null;
    }

    private string? get_sock_address () {
        var device = this.get_supported_display ();
        if (device == null)
            return null;

        return device.get_address ();
    }

    private bool migrate_from_spice () {
        GLib.List<GVirConfig.DomainDevice> new_devices = null;
        var devices = config.get_devices ();
        foreach (var device in devices) {
            if (device is GVirConfig.DomainGraphicsSpice ||
                device is GVirConfig.DomainChannel ||
                device is GVirConfig.DomainChardevSourceSpiceVmc ||
                device is GVirConfig.DomainRedirdev ||
                device is GVirConfig.DomainControllerUsb ||
                device is GVirConfig.DomainSound) {
                continue;
            }

            if (device is GVirConfig.DomainVideo) {
                var video = device as GVirConfig.DomainVideo;
                video.set_model (GVirConfig.DomainVideoModel.VIRTIO);
            }

            var device_xml = device.to_xml ();
            if (device_xml.has_prefix ("<audio"))
                continue;

            new_devices.prepend (device);
        }

        var dbus_display = new GVirConfig.DomainGraphicsDBus ();
        new_devices.prepend (dbus_display);

        new_devices.reverse ();
        config.set_devices (new_devices);

        try {
            this.domain.set_config (config);
        } catch (GLib.Error error) {
            critical ("Failed to move away from SPICE: %s", error.message);

            return false;
        }

        return true;
    }

    public void force_shutdown () {
        debug ("Force shutdown '%s'", this.title);

        try {
            this.domain.stop (0);
        } catch (GLib.Error error) {
            warning ("Failed to shutdown '%s': %s", this.title, error.message );
        }
    }
}
