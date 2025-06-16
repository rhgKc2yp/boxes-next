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
        string? metadata = get_metadata ("http://libosinfo.org/xmlns/libvirt/domain/1.0");
        string distro = "generic-os-logo";

        if (metadata == null)
            return null;

        Xml.Doc* doc = Xml.Parser.parse_memory (metadata, metadata.length);
        Xml.Node *root = doc->get_root_element ();

        for (Xml.Node* child = root->children; child != null; child = child->next) {
            string name = (string) child->name;
            string? id = child->get_prop ("id");

            if (name == "os") {
                Osinfo.Db db = Boxes.app.get_osinfo_db ();
                Osinfo.Os os = db.get_os (id);

                distro = os.get_distro () ?? distro;
            }
        }

        return "/org/gnome/Boxes/%s.svg".printf (distro);
    }

    public string? get_metadata (string xmlns = "https://gnomeboxes.org/xmlns") {
        string? metadata = null;
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);
            metadata = config.get_custom_xml (xmlns);
        } catch (GLib.Error error) {
            warning ("Failed to get config metadata: %s", error.message);
        }

        return metadata;

    }

    private void add_metadata (GVirConfig.Domain config, string[] metadata) {
        string version_tag = "version-" + Config.VERSION.replace (".", "-");
        string? xml_string = "<%s>".printf (version_tag);
        for (int i = 0; i < metadata.length; i += 2) {
            xml_string += GLib.Markup.printf_escaped ("<%s>%s</%s>", metadata[i], metadata[i+1], metadata[i]);
        }

        xml_string += "</%s>". printf (version_tag);

        try {
            config.set_custom_xml (xml_string, "boxes", "https://gnomeboxes.org/xmlns");
        } catch (GLib.Error error) {
            warning ("Failed to store OS metadata: %s", error.message);
        }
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

    private static void add_cdrom_device (GVirConfig.Domain config, string path) {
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
    }

    private void eject_cdrom () {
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
            var info = file.query_info ("unix::blocks", 0);
            var blocks = info.get_attribute_uint64 ("unix::blocks");

            return (blocks > 82696);
        } catch (GLib.Error error) {
            warning ("Failed to detect OS install in machine disk: %s", error.message);
        }

        return false;
    }

    /** Adds metadata to the libvirt domain config and re-adds cdrom device if
     * an operating system has not been installed in the disk. */
    public async void initial_setup (Virt.SourceMedia source_media) {
        try {
            GVirConfig.Domain config = domain.get_config (GVir.DomainXMLFlags.INACTIVE);

            bool installed = !source_media.is_installer_media;
            add_metadata (config, {
                "os-state", installed ? "installed" : "installing",
            });

            /* virt-install ejects the cdrom device on the fist boot. Let's re-add it
             * since there's no OS installed yet on the machine default disk. */
            if (!installed) {
                add_cdrom_device (config, yield source_media.get_path ());
            }

            domain.set_config (config);
        } catch (GLib.Error error) {
            warning ("Failed to re-add cdrom device: %s", error.message);
        }
    }

    /** Detects whether an operating system has been installed in the machine
     * disk. Also updates the machine metadata and ejects the cdrom (installation media). */
    public void finish_installation () {
        if (get_metadata_property ("os-state") == "installed") {
            /* Machine is marked as "installed". Nothing to do. */
            return;
        }

        if (os_is_installed()) {
            eject_cdrom ();

            var metadata = get_metadata ();
            set_metadata (metadata.replace ("installing", "installed"));
        }
    }
}

public errordomain Boxes.VMConfiguratorError {
    DISPLAY_CONFIG,
    DISPLAY_SOCK_ERROR,
    SPICE_MIGRATION,
}
