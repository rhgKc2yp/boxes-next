/* vm-info.vala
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

/**
 * Access to {@link GVir.Domain} and its {@link GVirConfig.Domain} XML for display and binding.
 *
 * Libvirt runtime state (`domain_state`, `is_running`, `state` properties) is refreshed from
 * the domain via {@link refresh_domain_state}, which {@link Virt.Machine} triggers on lifecycle signals.
 *
 * Persisted fields exposed as GObject properties (for example `title` and `ram_memory`) delegate
 * writes to {@link Virt.MachineEditor} once {@link bind_editor} has been called from {@link Virt.Machine}.
 *
 * @see Virt.Machine
 * @see Virt.MachineEditor
 */
public class Virt.MachineInfo: GLib.Object {
    private weak Virt.Machine machine;

    public MachineInfo (Virt.Machine machine) {
        this.machine = machine;

        /* Refresh user-visible properties when domain config changes. */
        machine.domain.updated.connect (() => {
            notify_property ("title");
        });
    }

    public string title {
        owned get {
            return get_machine_title ();
        }
        set {
            if (machine.editor == null) { // FIXME: do we need this checks since we are initializing now in one go
                critical ("MachineEditor not bound; cannot set VM title");
                return;
            }
            machine.editor.update_machine_title (value);
        }
    }

    public string logo {
        owned get {
            if (machine.metadata == null)
                return "";

            string? path = machine.metadata.get_os_logo ();
            if (path != null) {
                return path;
            }
            return "";
        }
    }

    public bool is_installing {
        get {
            if (machine.metadata == null)
                return false;

            return machine.metadata.get_metadata_property ("os-state") == "installing";
        }
    }

    public double ram_memory {
        get {
            return get_ram () * Osinfo.KIBIBYTES;
        }
        set {
            if (machine.editor == null) {
                critical ("MachineEditor not bound; cannot set VM RAM");
                return;
            }
            machine.editor.set_ram (value);
        }
    }

    public int spice_port {
        get {
            return get_spice_agent_port ();
        }
    }

    public GVir.DomainState domain_state { get; private set; default = GVir.DomainState.NONE; }

    public string state { get; private set; default = _("Powered Off"); }

    public bool is_running { get; private set; }

    public bool share_clipboard {
        get {
            if (machine.metadata == null)
                return false;

            /* We share clipboard by default, so anything different than "no" is considered enabled. */
            return machine.metadata.get_metadata_property ("share-clipboard") != "no";
        }

        set {
            if (machine.metadata == null) {
                warning ("Failed to load machine metadata");
                return;
            }

            machine.metadata.set_metadata_property ("share-clipboard", value ? "yes" : "no");
        }
    }

    public void refresh_domain_state () {
        try {
            var new_domain_state = machine.domain.get_info ().state;
            bool new_is_running = !(new_domain_state == GVir.DomainState.SHUTOFF || new_domain_state == GVir.DomainState.NONE);
            string new_state = new_is_running ? _("Running") : _("Powered Off");

            if (domain_state != new_domain_state) {
                domain_state = new_domain_state;
                notify_property ("domain-state");
            }
            if (is_running != new_is_running) {
                is_running = new_is_running;
                notify_property ("is-running");
            }
            if (state != new_state) {
                state = new_state;
                notify_property ("state");
            }

            debug ("'%s' machine state changed to: %s", machine.name, state);
        } catch (GLib.Error error) {
            warning ("Failed to get domain information: '%s'", machine.name);
        }
    }

    public string get_machine_title () {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            return config.get_title ();
        } catch (GLib.Error error) {
            warning ("Failed to fetch machine title, fallback to domain name: %s", error.message);
        }

        return machine.domain.get_name ();
    }

    public double get_ram () {
        double ram = 0;
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            ram = (double)config.get_memory (); // TODO: is it current_memory?
        } catch (GLib.Error error) {
            critical ("Failed to obtain virtual machine memory: %s", error.message);
        }

        return ram;
    }

    public uint64 get_vcpus () throws GLib.Error {
        GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        return config.get_vcpus ();
    }

    public string get_dbus_graphics_sock_address () throws Virt.MachineEditorError {
        GVirConfig.DomainGraphics graphics_device = get_display_device ();
        var dbus_graphics_device = graphics_device as GVirConfig.DomainGraphicsDBus;
        string? address = dbus_graphics_device.get_address ();
        if (address == null)
            throw new Virt.MachineEditorError.DISPLAY_SOCK_ERROR ("No DBus graphics display address available");

        return address;
    }

    public GVirConfig.DomainGraphics get_display_device () throws Virt.MachineEditorError {
        GLib.List<GVirConfig.DomainDevice>? devices = null;
        try {
            GVirConfig.Domain runtime_config = machine.domain.get_config (GVir.DomainXMLFlags.NONE);
            devices = runtime_config.get_devices ();
            foreach (var device in devices) {
                if (device is GVirConfig.DomainGraphicsDBus ||
                    device is GVirConfig.DomainGraphicsSpice) {
                    return device as GVirConfig.DomainGraphics;
                }
            }
        } catch (GLib.Error error) {
            throw new Virt.MachineEditorError.DISPLAY_CONFIG ("Failed to load VM config: %s", error.message);
        }

        throw new Virt.MachineEditorError.DISPLAY_CONFIG ("Could not find supported display config");
    }

    public int get_spice_agent_port () {
        int port = 5900;

        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.NONE);

            foreach (var device in config.get_devices ()) {
                if (!(device is GVirConfig.DomainGraphicsSpice))
                    continue;

                var spice_device = device as GVirConfig.DomainGraphicsSpice;
                port = spice_device.get_port ();
            }
        } catch (GLib.Error error) {
            warning ("Failed to get SPICE agent port: %s", error.message);
        }

        return port;
    }

    public string? get_cdrom_device_path () {
        var devices = new GLib.List<GVirConfig.DomainDevice> ();

        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            devices = config.get_devices ();
        } catch (GLib.Error error) {
            warning ("Failed to load domain config: %s", error.message);
        }

        foreach (GVirConfig.DomainDevice device in devices) {
            if (device is GVirConfig.DomainDisk) {
                var disk = device as GVirConfig.DomainDisk;

                if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.CDROM) {
                    return disk.get_source ();
                }
            }
        }

        return null;
    }

    public string? get_volume_name () {
        string? volume_name = null;
        var devices = new GLib.List<GVirConfig.DomainDevice> ();

        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            devices = config.get_devices ();
        } catch (GLib.Error error) {
            warning ("Failed to load domain config: %s", error.message);
        }

        foreach (GVirConfig.DomainDevice device in devices) {
            if (device is GVirConfig.DomainDisk) {
                var disk = device as GVirConfig.DomainDisk;

                if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.DISK) {
                    GLib.File volume_file = GLib.File.new_for_path (disk.get_source ());
                    volume_name = volume_file.get_basename ();

                    break;
                }
            }
        }

        return volume_name;
    }

    public string? get_metadata_property (string property) {
        if (machine.metadata == null)
            return null;

        return machine.metadata.get_metadata_property (property);
    }

    public string? get_os_logo () {
        if (machine.metadata == null)
            return null;

        return machine.metadata.get_os_logo ();
    }

    public GLib.ListStore get_bootable_devices () {
        GLib.ListStore list = new GLib.ListStore (typeof (Virt.BootOption));

        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);

            var os = config.get_os ();
            var boot_devices = os.get_boot_devices ();
            foreach (var device in boot_devices) {
                /* We don't setup nor offer Floppy Drive neither Network boot. */
                if (device == GVirConfig.DomainOsBootDevice.FD ||
                    device == GVirConfig.DomainOsBootDevice.NETWORK)
                    continue;

                list.append (new Virt.BootOption (device));
            }
        } catch (GLib.Error error) {
            warning ("Failed to load list of bootable devices: %s", error.message);
        }

        return list;
    }

    public uint get_vsock_device_address () throws GLib.Error {
        GVirConfig.DomainVsock? vsock_device = null;
        GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);

        foreach (var device in config.get_devices ()) {
            if (device is GVirConfig.DomainVsock) {
                vsock_device = device as GVirConfig.DomainVsock;
                break;
            }
        }

        if (vsock_device == null)
            return 0;

        return vsock_device.get_cid_address();
    }
}
