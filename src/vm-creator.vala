/* vm-creator.vala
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
 * Creates a {@link Virt.Machine} from a {@link Virt.SourceMedia} file
 *
 * //Virt.VMCreator// is a [[https://en.wikipedia.org/wiki/Builder_pattern|builder object]]
 * for constructing virtual machines from a source file, handling user preferences.
 *
 * //Virt.VMCreator// is initialized with a {@link Virt.SourceMedia} file,
 * and its object properties reflect the recommended/desired configuration for the
 * virtual machine being created.
 *
 * Once the source media file has been detected and user preferences have been gathered,
 * {@link Virt.VMCreator.create} can create a virtual machine.
 *
 * @see Virt.Machine
 * @see Virt.SourceMedia
 * @see Virt.Broker
 *
 */
public class Virt.VMCreator: GLib.Object {
    private GVirConfig.Domain config;
    public Virt.SourceMedia? source_media { get; private set; }

    public Osinfo.Os? os { get; set; }

    /** The amount of ''memory'' available to the VM being created. */
    public uint64 ram_memory { get; set; }
    public uint64 disk_size { get; set; }

    public string title { get; set; }
    public string domain_name;

    public bool use_uefi;

    public VMCreator (Virt.SourceMedia source_media) {
        this.source_media = source_media;

        os = source_media.get_os ();
        title = os.get_name ();
        load_recommended_resources ();
    }

    public async GVirConfig.Domain create () throws GLib.Error {
        config = new GVirConfig.Domain () {
            name = domain_name,
            memory = ram_memory / Osinfo.KIBIBYTES,
        };
        config.set_virt_type (GVirConfig.DomainVirtType.KVM);

        config.set_features ({
         "acpi",
        });

        set_cpu_config ();

        set_domain_os ();

        string source_path = yield source_media.get_path ();
        if (source_media.is_installer_media) {
            add_cdrom_device (source_path);
        }
        add_disk (source_path);

        add_input_device (GVirConfig.DomainInputDeviceType.MOUSE);
        add_input_device (GVirConfig.DomainInputDeviceType.KEYBOARD);
        add_input_device (GVirConfig.DomainInputDeviceType.TABLET);

        add_video_device ();

        add_network_device ();

        add_graphics_device ();

        add_metadata ({
            "osinfo-os-id", os.get_id (),
            "installation-state", "installing",
        });

        return config;

    }

    public void load_recommended_resources () {
        Osinfo.ResourcesList resources_list = os.get_recommended_resources ();
        var resources = resources_list.get_nth (0) as Osinfo.Resources;

        ram_memory = resources.ram;
        disk_size = resources.storage;
    }

    private void set_domain_os () {
        var domain_os = new GVirConfig.DomainOs ();
        domain_os.set_os_type (GVirConfig.DomainOsType.HVM);

        if (use_uefi) {
            domain_os.set_firmware (GVirConfig.DomainOsFirmware.EFI);
            domain_os.enable_firmware_feature ("secure-boot", false);
        }

        var boot_devices = new GLib.List<GVirConfig.DomainOsBootDevice> ();
        boot_devices.append (GVirConfig.DomainOsBootDevice.CDROM);
        boot_devices.append (GVirConfig.DomainOsBootDevice.HD);
        domain_os.set_boot_devices (boot_devices);
        domain_os.enable_boot_menu (true);

        config.set_os (domain_os);
    }

    private void set_cpu_config () {
        var cpu = new GVirConfig.DomainCpu ();
        cpu.set_mode (GVirConfig.DomainCpuMode.HOST_PASSTHROUGH);
        config.set_cpu (cpu);
    }

    private void add_input_device (GVirConfig.DomainInputDeviceType device_type) {
        var input = new GVirConfig.DomainInput ();

        input.set_device_type (device_type);
        input.set_bus (device_type == GVirConfig.DomainInputDeviceType.TABLET ?
                       GVirConfig.DomainInputBus.USB : GVirConfig.DomainInputBus.PS2);

        config.add_device (input);
    }

    private int8 dev_index = 0;
    private void add_cdrom_device (string source) {
        var disk = new GVirConfig.DomainDisk ();
        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_source (source);
        disk.set_target_bus (GVirConfig.DomainDiskBus.SATA);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.CDROM);

        var dev_letter_str = ((char) (dev_index + 97)).to_string ();
        disk.set_target_dev ("vd" + dev_letter_str);
        dev_index++;

        config.add_device (disk);
    }

    private void add_disk (string source_media_path) {
        string path = source_media_path;
        if (source_media.is_installer_media) {
            path = Boxes.libvirt_broker.get_storage_pool_path (domain_name);
        }

        var disk = new GVirConfig.DomainDisk ();
        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.DISK);
        disk.set_source (path);

        var driver = new GVirConfig.DomainDiskDriver ();
        driver.set_name ("qemu");
        driver.set_format (GVirConfig.DomainDiskFormat.QCOW2);
        driver.set_cache (GVirConfig.DomainDiskCacheType.WRITEBACK);
        driver.set_discard (GVirConfig.DomainDiskDriverDiscard.UNMAP); // virtio
        disk.set_driver (driver);

        // virtio
        disk.set_target_bus (GVirConfig.DomainDiskBus.SATA); // q35 machine type
        var dev_letter_str = ((char) (dev_index + 97)).to_string ();
        disk.set_target_dev ("sd" + dev_letter_str);
        dev_index++;

        config.add_device (disk);
    }

    private void add_video_device () {
        var video = new GVirConfig.DomainVideo ();
        video.set_model (GVirConfig.DomainVideoModel.VIRTIO);

        config.add_device (video);
    }

    private void add_network_device () {
        var iface = new GVirConfig.DomainInterfaceUser ();
        iface.set_model ("virtio");

        config.add_device (iface);
    }

    private void add_graphics_device () {
        config.add_device (new GVirConfig.DomainGraphicsDBus ());
    }

    private void add_metadata (string[] metadata) {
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
}
