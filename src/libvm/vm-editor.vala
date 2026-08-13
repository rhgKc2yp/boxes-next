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

    /**
     * Parse port forwards from domain XML.
     * Returns array of PortForward objects extracted from qemu:commandline.
     */
    public PortForward[] get_port_forwarding () throws GLib.Error {
        var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        string xml = config.to_xml ();
        var forwards = new GenericArray<PortForward> ();

        Xml.Doc* doc = Xml.Parser.parse_memory (xml, xml.length);
        if (doc == null)
            throw new GLib.Error.literal (Quark.from_string ("vm-editor"), 0, "Failed to parse domain XML");

        Xml.XPath.Context* xpath_ctx = new Xml.XPath.Context (doc);
        if (xpath_ctx == null) {
            delete doc;
            throw new GLib.Error.literal (Quark.from_string ("vm-editor"), 0, "Failed to create XPath context");
        }

        xpath_ctx->register_ns ("qemu", "http://libvirt.org/schemas/domain/qemu/1.0");

        Xml.XPath.Object* xpath_obj = xpath_ctx->eval_expression (
            "//qemu:commandline/qemu:arg[starts-with(@value, 'user,id=net0')]/@value"
        );

        if (xpath_obj != null && xpath_obj->type == Xml.XPath.ObjectType.NODESET) {
            Xml.XPath.NodeSet* nodeset = xpath_obj->nodesetval;

            if (nodeset != null && nodeset->length () > 0) {
                for (int i = 0; i < nodeset->length (); i++) {
                    Xml.Node* node = nodeset->item (i);
                    string? netdev_args = node->get_content ();

                    if (netdev_args != null)
                        parse_netdev_args (netdev_args, forwards);
                }
            }
        }

        delete xpath_obj;
        delete xpath_ctx;
        delete doc;

        return forwards.data;
    }

    private void parse_netdev_args (string netdev_args, GenericArray<PortForward> forwards) {
        string[] parts = netdev_args.split (",");
        foreach (var part in parts) {
            if (!part.has_prefix ("hostfwd=tcp::"))
                continue;

            string fwd = part.substring ("hostfwd=tcp::".length);
            string[] ports = fwd.split ("-:");
            if (ports.length != 2)
                continue;

            uint host_port = (uint) int.parse (ports[0]);
            uint vm_port = (uint) int.parse (ports[1]);

            forwards.add (new PortForward () {
                vm_port = vm_port,
                host_port = host_port
            });
        }
    }

    public void set_port_forwarding (Virt.PortForward[] forwards) throws GLib.Error {
        var config = machine.domain.get_config (GVir.DomainXMLFlags.INACTIVE);
        string xml = config.to_xml ();
        xml = apply_port_forwarding_to_xml (xml, forwards);
        var updated_config = new GVirConfig.Domain.from_xml (xml);
        machine.domain.set_config (updated_config);
    }

    public static string apply_port_forwarding_to_xml (string xml, Virt.PortForward[] forwards) {
        string result = xml;

        // Remove existing qemu:commandline if present
        int cmd_start = result.index_of ("<qemu:commandline>");
        if (cmd_start >= 0) {
            int cmd_end = result.index_of ("</qemu:commandline>", cmd_start);
            if (cmd_end >= 0) {
                result = result.substring (0, cmd_start) + result.substring (cmd_end + "</qemu:commandline>".length);
            }
        }

        // Add namespace if not present
        if (!result.contains ("xmlns:qemu=")) {
            result = result.replace ("<domain type=\"kvm\">",
                               "<domain type=\"kvm\" xmlns:qemu=\"http://libvirt.org/schemas/domain/qemu/1.0\">");
        }

        // Build port forwarding string
        var hostfwd = new StringBuilder ();
        foreach (var forward in forwards) {
            if (hostfwd.len > 0)
                hostfwd.append (",");
            hostfwd.append_printf ("hostfwd=tcp::%u-:%u", forward.host_port, forward.vm_port);
        }

        // Build netdev arguments - always include basic user networking
        string netdev_args = hostfwd.len > 0 ? @"user,id=net0,$(hostfwd.str)" : "user,id=net0";

        string commandline = """
  <qemu:commandline>
    <qemu:arg value='-netdev'/>
    <qemu:arg value='%s'/>
    <qemu:arg value='-device'/>
    <qemu:arg value='virtio-net-pci,netdev=net0,bus=pcie.0,addr=0x3'/>
  </qemu:commandline>""".printf (netdev_args);

        result = result.replace ("</domain>", commandline + "\n</domain>");
        return result;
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
