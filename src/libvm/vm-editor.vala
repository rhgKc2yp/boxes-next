/* vm-editor.vala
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
 * Mutates the persistent {@link GVirConfig.Domain} of a {@link Virt.Machine} via {@link GVir.Domain}.
 *
 * @see Virt.Machine
 * @see Virt.MachineInfo
 * @see GVirConfig.Domain
 */
public class Virt.MachineEditor: GLib.Object {
    private weak Virt.Machine machine;

    public MachineEditor (Virt.Machine machine) {
        this.machine = machine;
    }

    public string? get_xml () {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);

            return config.to_xml ();
        } catch (GLib.Error error) {
            warning ("Failed to get domain XML: %s", error.message);

            return null;
        }
    }

    public void set_xml (string xml) throws GLib.Error {
        var new_config = new GVirConfig.Domain.from_xml (xml);

        machine.domain.set_config (new_config);
    }

    public void update_machine_title (string title) {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.set_title (title);
            machine.domain.set_config (config);
            machine.info.notify_property ("title");
        } catch (GLib.Error error) {
            critical ("Failed to update machine title: %s", error.message);
        }
    }

    public void set_ram (double value) {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.memory = (uint64)value / Osinfo.KIBIBYTES;

            if (config.get_class ().find_property ("current-memory") != null)
                config.set ("current-memory", config.memory);

            machine.domain.set_config (config);
            machine.info.notify_property ("ram-memory");
        } catch (GLib.Error error) {
            critical (error.message);
        }
    }

    public void set_vcpus (uint64 vcpus) throws GLib.Error {
        if (machine.info.get_vcpus () == vcpus)
            return;

        GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        config.set_vcpus (vcpus);

        if (config.get_class ().find_property ("current-vcpus") != null)
            config.set ("current-vcpus", vcpus);

        var guest_topology = new GVirConfig.CapabilitiesCpuTopology ();
        guest_topology.set_cores (vcpus);
        guest_topology.set_sockets (1);
        guest_topology.set_threads (1);

        var cpu = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE).get_cpu ();
        cpu.set_topology (guest_topology);
        config.set_cpu (cpu);

        machine.domain.set_config (config);
    }

    public void add_cdrom_device (string path) {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();
            foreach (GVirConfig.DomainDevice device in devices) {
                if (device is GVirConfig.DomainDisk) {
                    var disk = device as GVirConfig.DomainDisk;

                    if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.CDROM) {
                        disk.set_source (path);

                        break;
                    }
                }
            }

            config.set_devices (devices);
            machine.domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to add cdrom device: %s", error.message);
        }
    }

    public void create_cdrom_device () {
        var disk = new GVirConfig.DomainDisk ();

        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.CDROM);
        disk.set_driver_name ("qemu");
        disk.set_driver_format (GVirConfig.DomainDiskFormat.RAW);
        disk.set_target_dev ("hdc");
        disk.set_target_bus (GVirConfig.DomainDiskBus.SATA);
        disk.set_startup_policy (GVirConfig.DomainDiskStartupPolicy.MANDATORY);

        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.add_device (disk);
            machine.domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to create cdrom device: %s", error.message);
        }
    }

    public void eject_cdrom () {
        try {
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();

            foreach (var device in devices) {
                if (device is GVirConfig.DomainDisk) {
                    var disk = device as GVirConfig.DomainDisk;
                    if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.CDROM) {
                        disk.set_source ("");

                        break;
                    }
                }
            }

            config.set_devices (devices);
            machine.domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to eject cdrom device: %s", error.message);
        }
    }

    /**
     * Detects whether an operating system has been installed in the machine
     * disk. Also updates the machine metadata and ejects the cdrom (installation media).
     */
    public void finish_installation () {
        if (machine.metadata == null)
            return;

        if (machine.metadata.get_metadata_property ("os-state") == "installed") {
            /* Machine is marked as "installed". Nothing to do. */
            return;
        }

        /* Empty metadata means the VM was created with the Boxes SPICE version.
         * Let's recreate the metadata. */
        string? property = machine.metadata.get_metadata_property ("os-state");
        if (property == null) {
            machine.metadata.set_metadata_property ("os-state", "installed");
        }

        // A non-empty storage means that an OS is installed.
        if (!machine.storage.is_empty ()) {
            eject_cdrom ();

            string? os_state = machine.metadata.get_metadata_property ("os-state");
            if (os_state == "installing") {
                machine.metadata.set_metadata_property ("os-state", "installed");
            }

            machine.info.notify_property ("is-installing");
            machine.info.notify_property ("logo");
        }
    }

    public void set_boot_device (GVirConfig.DomainOsBootDevice device) {
        GVirConfig.DomainOs? os;
        try {
            /* Let's copy all the DomainOs properties. */
            GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            os = new GVirConfig.DomainOs.from_xml (config.get_os ().to_xml ());

            var boot_devices = os.get_boot_devices ();
            boot_devices.remove (device);
            boot_devices.prepend (device);
            os.set_boot_devices (boot_devices);

            config.set_os (os);
            machine.domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to get domain OS information: %s", error.message);
            return;
        }
    }

    public void add_vsock_device (uint cid) throws GLib.Error {
        GVirConfig.Domain config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();

        var vsock = new GVirConfig.DomainVsock ();
        vsock.set_cid_address (cid);

        config.add_device (vsock);
        machine.domain.set_config (config);
    }

    public PortForward[] get_port_forwarding () throws GLib.Error {
        var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();
        var forwards = new GenericArray<PortForward> ();

        foreach (var device in devices) {
            var iface = device as GVirConfig.DomainInterfaceUser;
            if (iface == null)
                continue;

            foreach (var port_forward in iface.get_port_forwards ()) {
                foreach (var range in port_forward.get_ranges ()) {
                    if (range.get_exclude ())
                        continue;

                    uint vm_port = range.get_to ();
                    if (vm_port == 0)
                        vm_port = range.get_start ();

                    forwards.add (new PortForward () {
                        host_port = range.get_start (),
                        vm_port = vm_port,
                    });
                }
            }
        }

        return forwards.data;
    }

    public void set_port_forwarding (Virt.PortForward[] forwards) throws GLib.Error {
        var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();

        foreach (var device in devices) {
            var iface = device as GVirConfig.DomainInterfaceUser;
            if (iface == null)
                continue;

            var port_forwards = new GLib.List<GVirConfig.DomainInterfacePortForward> ();
            if (forwards.length > 0) {
                var port_forward = new GVirConfig.DomainInterfacePortForward ();
                port_forward.set_proto (GVirConfig.DomainInterfacePortForwardProto.TCP);

                foreach (var forward in forwards) {
                    var range = new GVirConfig.DomainInterfacePortForwardRange ();
                    range.set_start (forward.host_port);
                    range.set_to (forward.vm_port);

                    port_forward.add_range (range);
                }

                port_forwards.append (port_forward);
            }

            iface.set_port_forwards (port_forwards);
            config.set_devices (devices);
            machine.domain.set_config (config);

            break;
        }
    }
}

/**
 * Maps a boot device option to a translatable string.
 **/
public class Virt.BootOption: GLib.Object {
    public GVirConfig.DomainOsBootDevice device;
    public string title { get; set; }

    public BootOption (GVirConfig.DomainOsBootDevice device) {
        this.device = device;

        if (device == GVirConfig.DomainOsBootDevice.CDROM)
            title = _("CDROM");
        else if (device == GVirConfig.DomainOsBootDevice.HD)
            title = _("Hard Drive");
    }

    public string to_string () {
        return title;
    }
}

public class Virt.PortForward : GLib.Object {
    public uint vm_port { get; set; }
    public uint host_port { get; set; }
}

public errordomain Virt.MachineEditorError {
    DISPLAY_CONFIG,
    DISPLAY_SOCK_ERROR,
}
