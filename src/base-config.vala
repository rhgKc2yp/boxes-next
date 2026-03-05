public class Virt.BaseConfig: GLib.Object {
    public GVirConfig.Domain domain;

    public string domain_name;
    public uint64 disk_size;

    public BaseConfig (string domain_name,
                       string title,
                       Osinfo.Os os,
                       Virt.Resources resources,
                       bool uefi,
                       Virt.SourceMedia source_media) {
        this.domain_name = domain_name;

        domain = new GVirConfig.Domain () {
            current_memory = resources.memory / Osinfo.KIBIBYTES,
            memory = resources.disk / Osinfo.KIBIBYTES,
            name = domain_name,
            title = title,
        };

        /* Metadata */
        Virt.MachineMetadata.set_os (domain, os);
        Virt.MachineMetadata.add_metadata (domain, {
            /* "installing" means the installation media is going to boot first.
             * "installed" means the disk will boot first. */
            "os-state", source_media.is_installer_media ? "installing" : "installed",
        });

        domain.set_virt_type (GVirConfig.DomainVirtType.KVM);

        add_cpu ();
        add_domain_os (uefi);

        if (uefi) {
            domain.set_features ({"acpi"});
        }

        string source_path = source_media.get_path ();
        if (source_media.is_installer_media) {
            add_cdrom_device (source_path);
        }

        add_disk (source_media.is_installer_media, source_path);
        add_graphics_device ();
        add_video_device ();
        add_network_device ();

        add_input_device (GVirConfig.DomainInputDeviceType.MOUSE);
        add_input_device (GVirConfig.DomainInputDeviceType.KEYBOARD);
        add_input_device (GVirConfig.DomainInputDeviceType.TABLET);
    }

    private void add_cpu () {
        var cpu = new GVirConfig.DomainCpu ();
        cpu.set_mode (GVirConfig.DomainCpuMode.HOST_PASSTHROUGH);

        domain.set_cpu (cpu);
    }

    private void add_domain_os (bool uefi) {
        var domain_os = new GVirConfig.DomainOs ();
        domain_os.set_os_type (GVirConfig.DomainOsType.HVM);

        if (uefi) {
            domain_os.set_firmware (GVirConfig.DomainOsFirmware.EFI);
            domain_os.enable_firmware_feature ("secure-boot", false);
        }

        var boot_devices = new GLib.List<GVirConfig.DomainOsBootDevice> ();
        boot_devices.append (GVirConfig.DomainOsBootDevice.CDROM);
        boot_devices.append (GVirConfig.DomainOsBootDevice.HD);
        domain_os.set_boot_devices (boot_devices);
        domain_os.enable_boot_menu (true);

        domain.set_os (domain_os);
    }

    private int8 dev_index = 0;
    private void add_cdrom_device (string source_path) {
        var disk = new GVirConfig.DomainDisk ();
        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_source (source_path);
        disk.set_target_bus (GVirConfig.DomainDiskBus.SATA);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.CDROM);

        var dev_letter_str = ((char) (dev_index + 97)).to_string ();
        disk.set_target_dev ("vd" + dev_letter_str);
        dev_index++;

        domain.add_device (disk);
    }

    private void add_disk (bool is_installer_media, string source_path) {
        string path = source_path;
        if (is_installer_media) {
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

        domain.add_device (disk);
    }

    private void add_graphics_device () {
        domain.add_device (new GVirConfig.DomainGraphicsDBus ());
    }

    private void add_video_device () {
        var video = new GVirConfig.DomainVideo ();
        video.set_model (GVirConfig.DomainVideoModel.VIRTIO);

        domain.add_device (video);
    }

    private void add_network_device () {
        var iface = new GVirConfig.DomainInterfaceUser ();
        iface.set_model ("virtio");

        domain.add_device (iface);
    }

    private void add_input_device (GVirConfig.DomainInputDeviceType device_type) {
        var input = new GVirConfig.DomainInput ();

        input.set_device_type (device_type);
        input.set_bus (device_type == GVirConfig.DomainInputDeviceType.TABLET ?
                       GVirConfig.DomainInputBus.USB : GVirConfig.DomainInputBus.PS2);

        domain.add_device (input);
    }
}
