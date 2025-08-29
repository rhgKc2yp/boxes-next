/* vm-configurator.vala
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
 * Configures the {@link GVirConfig.Domain} of a {@link Virt.Machine}
 *
 * @see Virt.Machine
 * @see GVirConfig.Domain
 *
 */
public class Virt.VMConfigurator: GLib.Object {
    private GVir.Domain domain;

    public VMConfigurator (GVir.Domain domain) {
        this.domain = domain;
    }

    public string get_machine_title () {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            return config.get_title ();
        } catch (GLib.Error error) {
            warning ("Failed to fetch machine title, fallback to domain name: %s", error.message);
        }

        return domain.get_name ();
    }

    public void update_machine_title (string title) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.set_title (title);
            domain.set_config (config);
        } catch (GLib.Error error) {
            critical ("Failed to update machine title: %s", error.message);
        }
    }

    public double get_ram () {
        double ram = 0;
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            ram = (double)config.get_memory (); // TODO: is it current_memory?
        } catch (GLib.Error error) {
            critical ("Failed to obtain virtual machine memory: %s", error.message);
        }

        return ram;
    }

    public void set_ram (double value) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.memory = (uint64)value / Osinfo.KIBIBYTES;

            if (config.get_class ().find_property ("current-memory") != null)
                config.set ("current-memory", config.memory);

            domain.set_config (config);
        } catch (GLib.Error error) {
            critical (error.message);
        }
    }

    public double get_disk_size () {
        try {
            GVir.StorageVol? volume = Boxes.libvirt_broker.get_storage_volume (domain.get_name ());
            if (volume == null)
                return 0;

            GVir.StorageVolInfo volume_info = volume.get_info ();

            return volume_info.capacity;
        } catch (GLib.Error error) {
            warning ("Failed to get disk size for '%s': %s", domain.get_name (), error.message);
        }

        return 0;
    }

    public void set_disk_size (uint64 disk_size) {
        try {
            GVir.StorageVol? volume = Boxes.libvirt_broker.get_storage_volume (domain.get_name ());
            if (volume == null)
                return;

            volume.resize (disk_size, GVir.StorageVolResizeFlags.SHRINK);

        } catch (GLib.Error error) {
            warning ("Failed to set disk size for '%s': %s", domain.get_name (), error.message);
        }
    }

    public string get_dbus_graphics_sock_address () throws Boxes.VMConfiguratorError {
        GVirConfig.DomainGraphics graphics_device = get_display_device ();
        var dbus_graphics_device = graphics_device as GVirConfig.DomainGraphicsDBus;
        string? address = dbus_graphics_device.get_address ();
        if (address == null)
            throw new Boxes.VMConfiguratorError.DISPLAY_SOCK_ERROR ("No DBus graphics display address available");

        return address;
    }

    public GVirConfig.DomainGraphics get_display_device () throws Boxes.VMConfiguratorError {
        GLib.List<GVirConfig.DomainDevice>? devices = null;
        try {
            GVirConfig.Domain runtime_config = domain.get_config (GVir.DomainXMLFlags.NONE);
            devices = runtime_config.get_devices ();
            foreach (var device in devices) {
                if (device is GVirConfig.DomainGraphicsDBus ||
                    device is GVirConfig.DomainGraphicsSpice) {
                    return device as GVirConfig.DomainGraphics;
                }
            }
        } catch (GLib.Error error) {
            throw new Boxes.VMConfiguratorError.DISPLAY_CONFIG ("Failed to load VM config: %s", error.message);
        }

        throw new Boxes.VMConfiguratorError.DISPLAY_CONFIG ("Could not find supported display config");
    }

    public void migrate_from_spice () throws Boxes.VMConfiguratorError.SPICE_MIGRATION {
        GLib.List<GVirConfig.DomainDevice> new_devices = null;

        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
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
            domain.set_config (config);
        } catch (GLib.Error error) {
            throw new Boxes.VMConfiguratorError.SPICE_MIGRATION ("Failed to migrate display config from SPICE: %s", error.message);
        }
    }

    public string? get_cdrom_device_path () {
        var devices = new GLib.List<GVirConfig.DomainDevice> ();

        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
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

    public void add_cdrom_device (string path) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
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
            domain.set_config (config);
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
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.add_device (disk);
            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to create cdrom device: %s", error.message);
        }
    }

    public void eject_cdrom () {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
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
            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to eject cdrom device: %s", error.message);
        }
    }

    private bool os_is_installed () {
        try {
            string path = Path.build_filename (Environment.get_user_data_dir (),
                                               "images",
                                               domain.get_name () + ".qcow2");
            var file = GLib.File.new_for_path (path);

            /* Handle disks from the Boxes SPICE version. */
            if (!file.query_exists (Boxes.app.cancellable)) {
                path = Path.build_filename (Environment.get_user_data_dir (),
                                            "gnome-boxes", "images",
                                            domain.get_name ());
                file = GLib.File.new_for_path (path);
            }

            var info = file.query_info ("unix::blocks", 0);
            var blocks = info.get_attribute_uint64 ("unix::blocks");

            return (blocks > 82696);
        } catch (GLib.Error error) {
            warning ("Failed to detect OS install in machine disk: %s", error.message);
        }

        return false;
    }

    /**
     * Adds metadata to the libvirt domain config and re-adds cdrom device if
     * an operating system has not been installed in the disk.
     */
    public async void initial_setup (Virt.SourceMedia source_media) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);

            bool installed = !source_media.is_installer_media;
            Virt.MachineMetadata.add_metadata (config, {
                "os-state", installed ? "installed" : "installing",
            });
            domain.set_config (config);

            /* virt-install ejects the cdrom device on the fist boot. Let's re-add it
             * since there's no OS installed yet on the machine default disk. */
            if (!installed) {
                add_cdrom_device (yield source_media.get_path ());
            } else {
                create_cdrom_device ();
            }
        } catch (GLib.Error error) {
            warning ("Failed to re-add cdrom device: %s", error.message);
        }
    }

    /**
     * Detects whether an operating system has been installed in the machine
     * disk. Also updates the machine metadata and ejects the cdrom (installation media).
     */
    public void finish_installation () {
        if (get_metadata_property ("os-state") == "installed") {
            /* Machine is marked as "installed". Nothing to do. */
            return;
        }

        /* Empty metadata means the VM was created with the Boxes SPICE version.
         * Let's recreate the metadata. */
        string? property = get_metadata_property ("os-state");
        if (property == null) {
            try {
                GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
                Virt.MachineMetadata.add_metadata (config, {
                    "os-state", "installed",
                 });
                 domain.set_config (config);
            } catch (GLib.Error error) {
                warning ("Failed to migrate metadata from SPICE VM: %s", error.message);
            }
        }

        if (os_is_installed ()) {
            eject_cdrom ();

            try {
                GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);

                var metadata = Virt.MachineMetadata.get_metadata (config);
                Virt.MachineMetadata.set_metadata (config, metadata.replace ("installing", "installed"));
                domain.set_config (config);
            } catch (GLib.Error error) {
                warning ("Failed to set VM metadata: %s", error.message);
            }
        }
    }

    public string? get_metadata_property (string property) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            return Virt.MachineMetadata.get_metadata_property (config, property);
        } catch (GLib.Error error) {
            warning ("Failed to get metadata for property '%s': %s", property, error.message);
        }

        return null;
    }

    public string? get_os_logo () {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);

            return Virt.MachineMetadata.get_os_logo (config);
        } catch (GLib.Error error) {
            warning ("Failed to get operating system logo: %s", error.message);
        }

        return null;
    }

    public GLib.ListStore get_bootable_devices () {
        GLib.ListStore list = new GLib.ListStore (typeof (Virt.BootOption));;

        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);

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

    public void set_boot_device (GVirConfig.DomainOsBootDevice device) {
        GVirConfig.DomainOs? os;
        try {
            /* Let's copy all the DomainOs properties. */
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            os = new GVirConfig.DomainOs.from_xml (config.get_os ().to_xml ());

            var boot_devices = os.get_boot_devices ();
            boot_devices.remove (device);
            boot_devices.prepend (device);
            os.set_boot_devices (boot_devices);

            config.set_os (os);
            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to get domain OS information: %s", error.message);
            return;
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

public errordomain Boxes.VMConfiguratorError {
    DISPLAY_CONFIG,
    DISPLAY_SOCK_ERROR,
    SPICE_MIGRATION,
}
