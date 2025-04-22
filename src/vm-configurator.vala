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

    public string? get_os_logo () {
        string? metadata = get_metadata ();
        string distro = "generic-os-logo";

        if (metadata == null)
            return null;

        Xml.Doc* doc = Xml.Parser.parse_memory (metadata, metadata.length);
        Xml.Node *root = doc->get_root_element ();

        for (Xml.Node* child = root->children; child != null; child = child->next) {
            string name = (string) child->name;
            string? content = child->get_content ();

            if (name == "osinfo-os-id") {
                Osinfo.Db db = Boxes.app.get_osinfo_db ();
                Osinfo.Os os = db.get_os (content);

                distro = os.get_distro () ?? distro;
            }
        }

        return "/org/gnome/Boxes/%s.svg".printf (distro);
    }

    public string? get_metadata () {
        string? metadata = null;
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            metadata = config.get_custom_xml ("https://gnomeboxes.org/xmlns");
        } catch (GLib.Error error) {
            warning ("Failed to get config metadata: %s", error.message);
        }

        return metadata;

    }

    public void set_metadata (string metadata) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            config.set_custom_xml (metadata, "boxes", "https://gnomeboxes.org/xmlns");

            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to set config metadata: %s", error.message);
        }
    }

    public string? get_metadata_property (string key) {
        string? metadata = get_metadata ();
        if (metadata == null)
            return null;

        Xml.Doc* doc = Xml.Parser.parse_memory (metadata, metadata.length);
        Xml.Node *root = doc->get_root_element ();

        for (Xml.Node* child = root->children; child != null; child = child->next) {
            string name = (string) child->name;

            if (name == key) {
                return child->get_content ();
            }
        }

        return null;
    }

    public void finish_installation () {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.NONE);
            GLib.List<GVirConfig.DomainDevice> devices = config.get_devices ();

            bool os_is_installed = false;
            GVirConfig.DomainDisk? cdrom_device = null;
            foreach (var device in devices) {
                if (device is GVirConfig.DomainDisk) {
                    var disk = device as GVirConfig.DomainDisk;
                    if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.CDROM) {
                        cdrom_device = disk;
                    }

                    if (disk.get_guest_device_type () == GVirConfig.DomainDiskGuestDeviceType.DISK) {
                        var volume = Boxes.libvirt_broker.get_storage_volume (config.name);
                        var info = volume.get_info ();
                        os_is_installed = info.allocation >= Osinfo.MEBIBYTES;
                    }
                }
            }

            if (os_is_installed && cdrom_device != null) {
                cdrom_device.set_startup_policy (GVirConfig.DomainDiskStartupPolicy.OPTIONAL);
                cdrom_device.set_source ("");

                debug ("Ejecting cdrom virtual device");

                string? metadata = get_metadata ();
                metadata = metadata.replace ("installing", "installed");
                set_metadata (metadata);
            }

            config.set_devices (devices);
            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to eject cdrom device: %s", error.message);
        }
    }
}

public errordomain Boxes.VMConfiguratorError {
    DISPLAY_CONFIG,
    DISPLAY_SOCK_ERROR,
    SPICE_MIGRATION,
}
