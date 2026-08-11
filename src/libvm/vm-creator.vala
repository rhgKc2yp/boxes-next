/* vm-creator.vala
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
 * Creates a {@link Virt.Machine} from a {@link Virt.SourceMedia} file
 *
 * //Virt.MachineCreator// is a [[https://en.wikipedia.org/wiki/Builder_pattern|builder object]]
 * for constructing virtual machines from a source file, handling user preferences.
 *
 * //Virt.MachineCreator// is initialized with a {@link Virt.SourceMedia} file,
 * and its object properties reflect the recommended/desired configuration for the
 * virtual machine being created.
 *
 * Once the source media file has been detected and user preferences have been gathered,
 * {@link Libvirt.MachineCreator.create} uses [[https://linux.die.net/man/1/virt-install|virt-install]]
 * to create a Libvirt virtual machine.
 *
 * @see Virt.Machine
 * @see Virt.SourceMedia
 * @see Virt.Broker
 *
 */
public class Virt.MachineCreator: GLib.Object {
    public Virt.SourceMedia? source_media { get; private set; }
    public Osinfo.Os? os { get; set; }
    public double ram_memory { get; set; }
    public double disk_size { get; set; }
    public string title { get; set; }
    public string domain_name { get; set; }
    public bool use_uefi;

    private GVirConfig.Domain domain;
    private int8 dev_index = 0;
    private GLib.Settings? settings;

    public MachineCreator (Virt.SourceMedia source_media, GLib.Settings? settings = null) {
        this.source_media = source_media;
        this.settings = settings;

        os = source_media.os;
        title = os.get_name ();
        load_recommended_resources ();

        /* Sync Source Media OS with the user choice. */
        notify["os"].connect (() => { source_media.os = os; });
    }

    private void load_recommended_resources () {
        Osinfo.ResourcesList resources_list = os.get_recommended_resources ();

        if (resources_list.get_length () == 0)
            resources_list = os.get_minimum_resources ();

        var resources = resources_list.get_nth (0) as Osinfo.Resources;
        ram_memory = (double)resources.ram;
        disk_size = (double)resources.storage;
    }

    public async GVirConfig.Domain create_domain_config () throws Virt.VMCreationError {
        dev_index = 0;
        uint64 memory_kib = (uint64) ram_memory / Osinfo.KIBIBYTES;

        domain = new GVirConfig.Domain () {
            current_memory = memory_kib,
            memory = memory_kib,
            name = domain_name,
            title = title,
        };

        bool is_installer_media = source_media.is_installer_media;
        string logo = Virt.MachineMetadata.logo_file_exists (os.short_id) ? os.short_id :
            Virt.MachineMetadata.logo_file_exists (os.distro) ? os.distro : "";

        Virt.MachineMetadata.set_initial_metadata (domain, {
            "os-state", is_installer_media ? "installing" : "installed",
            "install-source", is_installer_media ? "installer-media" : "disk-image",
            "version", Markup.escape_text (Config.VERSION),
            "commit", Config.COMMIT,
            "osinfo-id", Markup.escape_text (os.get_id ()),
            "managed", "yes",
            "creation-date", new DateTime.now_local ().to_unix ().to_string (),
            "vendor", logo,
        });

        domain.set_virt_type (GVirConfig.DomainVirtType.KVM);

        add_cpu ();
        add_clock ();
        add_domain_os (use_uefi);
        add_power_management_device ();

        domain.set_features ({"acpi"});

        string source_path = source_media.get_path ();
        /* For installed_media we set an empty CDROM device, so that one can be attached
         * later in the Properties dialog. */
        add_cdrom_device (source_media.is_installer_media ? source_path : "");

        add_disk (source_media.is_installer_media, source_path);
        add_graphics_device ();
        add_video_device ();
        add_audio_device ();

        add_input_device (GVirConfig.DomainInputDeviceType.MOUSE);
        add_input_device (GVirConfig.DomainInputDeviceType.KEYBOARD);
        add_input_device (GVirConfig.DomainInputDeviceType.TABLET);

        add_spice_agent_channel ();

        add_os_specifics ();

        return domain;
    }

    private void add_os_specifics () {
        if (os.family == "linux")
            add_linux_specifics ();

        if (os.family == "winnt" || os.family == "win9x")
            add_windows_specifics ();

        if (os.id == "http://microsoft.com/win/11")
            add_tpm_device ();
    }

    private void add_tpm_device () {
        try {
            var object =
                new GVirConfig.Object.from_xml (typeof (GVirConfig.DomainDevice), "tpm", "",
                    "<tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>");
            domain.add_device (object as GVirConfig.DomainDevice);
        } catch (GLib.Error error) {
            warning ("Failed to create TPM device: %s", error.message);
        }
    }

    private void add_linux_specifics () {
        if (FileUtils.test ("/dev/vhost-vsock", GLib.FileTest.EXISTS))
            add_vsock_device ();

        add_linux_port_forwarding ();
    }

    private void add_windows_specifics () {
        add_user_network_device ();
    }

    private void add_user_network_device () {
        var iface = new GVirConfig.DomainInterfaceUser ();

        if (source_media.supports_virtio_net)
            iface.set_model ("virtio");

        domain.add_device (iface);
    }

    /* We want each VM to have an unique CID address, so Boxes stores the latest
     * address created and will create new VMs with the latest-cid-address + 1. */
    private void add_vsock_device () {
        int address = 3;
        if (settings != null) {
            address = settings.get_int ("latest-cid-address") + 1;
            settings.set_int ("latest-cid-address", address);
        }

        var vsock = new GVirConfig.DomainVsock ();
        vsock.set_cid_address (address);

        domain.add_device (vsock);
    }

    private void add_clock () {
        var clock = new GVirConfig.DomainClock ();
        clock.set_offset (GVirConfig.DomainClockOffset.LOCALTIME);

        GVirConfig.DomainTimer timer = new GVirConfig.DomainTimerRtc ();
        timer.set_tick_policy (GVirConfig.DomainTimerTickPolicy.CATCHUP);
        clock.add_timer (timer);

        timer = new GVirConfig.DomainTimerPit ();
        timer.set_tick_policy (GVirConfig.DomainTimerTickPolicy.DELAY);
        clock.add_timer (timer);

        timer = new GVirConfig.DomainTimerHpet ();
        timer.set_present (false);
        clock.add_timer (timer);

        domain.set_clock (clock);
    }

    private void add_cpu () {
        uint64 n_cpus = Broker.get_default ().host_resources.cpus;

        var cpu = new GVirConfig.DomainCpu ();
        cpu.set_mode (GVirConfig.DomainCpuMode.HOST_PASSTHROUGH);

        domain.vcpu = n_cpus;

        domain.set_cpu (cpu);
    }

    private void add_domain_os (bool uefi) {
        var domain_os = new GVirConfig.DomainOs ();
        domain_os.set_os_type (GVirConfig.DomainOsType.HVM);

        if (source_media.prefers_q35)
            domain_os.set_machine ("q35");

        if (uefi) {
            domain_os.set_firmware (GVirConfig.DomainOsFirmware.EFI);

            /* Currently this only applies to Windows 11 */
            domain_os.enable_firmware_feature ("secure-boot", source_media.requires_secure_boot);
            domain_os.enable_firmware_feature ("enrolled-keys", source_media.requires_secure_boot);
        }


        var boot_devices = new GLib.List<GVirConfig.DomainOsBootDevice> ();
        boot_devices.append (GVirConfig.DomainOsBootDevice.CDROM);
        boot_devices.append (GVirConfig.DomainOsBootDevice.HD);
        domain_os.set_boot_devices (boot_devices);
        domain_os.enable_boot_menu (true);

        domain.set_os (domain_os);
    }

    private void add_power_management_device () {
        var pm = new GVirConfig.DomainPowerManagement ();

        /* Disable S3 and S4 states because of known issues in qemu/libvirt.
         * Virtio layer still lacks proper state save/restore for S3/S4.
         * This would cause guests to fail to wake up from suspend.
         * See also https://www.linux-kvm.org/page/PowerManagement */
        pm.set_mem_suspend_enabled (false);
        pm.set_disk_suspend_enabled (false);
        domain.set_power_management (pm);
    }

    private void add_cdrom_device (string source_path) {
        var disk = new GVirConfig.DomainDisk ();
        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_source (source_path);
        disk.set_target_bus (GVirConfig.DomainDiskBus.SATA);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.CDROM);
        disk.set_startup_policy (GVirConfig.DomainDiskStartupPolicy.OPTIONAL);

        var dev_letter_str = ((char) (dev_index + 97)).to_string ();
        disk.set_target_dev ("vd" + dev_letter_str);
        dev_index++;

        domain.add_device (disk);
    }

    private void add_disk (bool is_installer_media, string source_path) {
        string path = source_path;
        if (is_installer_media) {
            path = Virt.Storage.get_disk_path (domain_name);
        }

        var disk = new GVirConfig.DomainDisk ();
        disk.set_type (GVirConfig.DomainDiskType.FILE);
        disk.set_guest_device_type (GVirConfig.DomainDiskGuestDeviceType.DISK);
        disk.set_source (path);

        var driver = new GVirConfig.DomainDiskDriver ();
        driver.set_name ("qemu");
        driver.set_format (GVirConfig.DomainDiskFormat.QCOW2);
        driver.set_cache (GVirConfig.DomainDiskCacheType.WRITEBACK);
        driver.set_discard (GVirConfig.DomainDiskDriverDiscard.UNMAP);
        disk.set_driver (driver);

        var dev_letter_str = ((char) (dev_index + 97)).to_string ();
        if (source_media.supports_virtio_disk) {
            disk.set_target_bus (GVirConfig.DomainDiskBus.VIRTIO);
            disk.set_target_dev ("vd" + dev_letter_str);
        } else {
            if (source_media.prefers_q35) {
                disk.set_target_bus (GVirConfig.DomainDiskBus.SATA);
                disk.set_target_dev ("sd" + dev_letter_str);
            } else {
                disk.set_target_bus (GVirConfig.DomainDiskBus.IDE);
                disk.set_target_dev ("hd" + dev_letter_str);
            }
        }
        dev_index++;

        domain.add_device (disk);
    }

    private void add_graphics_device () {
        domain.add_device (new GVirConfig.DomainGraphicsDBus ());
    }

    private void add_spice_agent_channel () {
        /* Create spice-agent channel */
        var channel = new GVirConfig.DomainChannel ();
        channel.set_target_type (GVirConfig.DomainChannelTargetType.VIRTIO);
        channel.set_target_name ("com.redhat.spice.0");
        var vmc = new GVirConfig.DomainChardevSourceSpiceVmc ();
        channel.set_source (vmc);

        domain.add_device (channel);

        try {
            var graphics = new GVirConfig.DomainGraphicsSpice.from_xml ("<graphics type='spice' autoport='yes' listen='127.0.0.1'/>");
            domain.add_device (graphics);
        } catch (GLib.Error error) {
            warning ("Failed to create SPICE graphics device: %s", error.message);
        }
    }

    private void add_video_device () {
        var video = new GVirConfig.DomainVideo ();
        video.set_model (GVirConfig.DomainVideoModel.VIRTIO);

        domain.add_device (video);
    }

    private void add_audio_device () {
        var sound = new GVirConfig.DomainSound ();
        sound.set_model (GVirConfig.DomainSoundModel.ICH9);

        domain.add_device (sound);

        try {
            var server_name = Path.build_filename (Environment.get_user_runtime_dir (), "pulse", "native");

            /* DomainAudio created from XML because we lack a DomainAudio.set_id API in libvirt-glib.
             * Missing part of https://gitlab.com/libvirt/libvirt-glib/-/merge_requests/32 */
            string audio_xml = "<audio id='1' type='pulseaudio' serverName='%s'/>".printf (server_name);
            var audio = new GVirConfig.DomainAudio.from_xml (audio_xml);

            domain.add_device (audio);
        } catch (GLib.Error error) {
            warning ("Failed to add audio device: %s", error.message);
        }

    }

    private void add_linux_port_forwarding () {
        try {
            string xml = domain.to_xml ();
            /* We use qemu:commandline arguments for network so that we can have port forwarding. */
            xml = Virt.MachineEditor.apply_port_forwarding_to_xml (xml, new Virt.PortForward[0]);
            domain = new GVirConfig.Domain.from_xml (xml);
        } catch (GLib.Error error) {
            warning ("Failed to add network device: %s", error.message);
        }
    }

    private void add_input_device (GVirConfig.DomainInputDeviceType device_type) {
        var input = new GVirConfig.DomainInput ();

        input.set_device_type (device_type);
        input.set_bus (device_type == GVirConfig.DomainInputDeviceType.TABLET ?
                       GVirConfig.DomainInputBus.USB : GVirConfig.DomainInputBus.PS2);

        domain.add_device (input);
    }
}

public errordomain Virt.VMCreationError {
    FAILED_TO_CREATE_DOMAIN,
    FAILED_TO_CREATE_STORAGE_VOLUME,
    FAILED_TO_SPAWN_VIRT_INSTALL,
    FAILED_TO_GET_SOURCE_MEDIA_PATH,
}
