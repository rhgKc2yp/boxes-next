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
 * {@link Libvirt.VMCreator.create} uses [[https://linux.die.net/man/1/virt-install|virt-install]]
 * to create a Libvirt virtual machine.
 *
 * @see Virt.Machine
 * @see Virt.SourceMedia
 * @see Virt.Broker
 *
 */
public class Virt.VMCreator: GLib.Object {
    public Virt.SourceMedia? source_media { get; private set; }

    public Osinfo.Os? os { get; set; }

    /** The amount of ''memory'' available to the VM being created. */
    public uint64 ram_memory { get; set; }
    public uint64 disk_size { get; set; }

    public string title { get; set; }
    public string domain_name;

    public bool use_uefi;

    /** Emitted when the broker has successfully created a VM from this VMCreator. */
    public signal void created ();

    public VMCreator (Virt.SourceMedia source_media) {
        this.source_media = source_media;

        os = source_media.get_os ();
        title = os.get_name ();
        load_recommended_resources ();
    }

    public async void create () throws Boxes.VMCreationError {
        string[] args = build_args ();

        try {
            string path = yield source_media.get_path ();
            if (source_media.is_installer_media) {
                debug ("Source media is an installer media. Booting from installation cdrom...");

                //args += ("--disk=%s,device=cdrom").printf (path);
                args += ("--cdrom=%s").printf (path);
                args += ("--disk=,size=%" + uint64.FORMAT).printf (disk_size / Osinfo.GIBIBYTES);
            } else {
                debug ("Source media is a VM. Starting import...");

                args += "--import";
                args += ("--disk=%s").printf (path);
            }

            yield run_virt_install (args);
        } catch (GLib.Error error) {
            throw new Boxes.VMCreationError.FAILED_TO_GET_SOURCE_MEDIA_PATH (error.message);
        }
    }

    private void load_recommended_resources () {
        Osinfo.ResourcesList resources_list = os.get_recommended_resources ();
        var resources = resources_list.get_nth (0) as Osinfo.Resources;

        ram_memory = resources.ram;
        disk_size = resources.storage;
    }

    private async void run_virt_install (string[] args) throws Boxes.VMCreationError {
        try {
            if (!Process.spawn_async (null, args, null, SpawnFlags.SEARCH_PATH, null, null)) {
                warning ("Failed to launch virt-install with: %s", string.joinv (" ", args));
            }
        } catch (GLib.Error error) {
            throw new Boxes.VMCreationError.FAILED_TO_SPAWN_VIRT_INSTALL (error.message);
        }
    }

    private string[] build_args () {
        string[] args = {};

        args += "virt-install";
        args += "--connect=qemu:///session";
        args += "--memory=" + (ram_memory / Osinfo.MEBIBYTES).to_string ();
        args += "--vcpus=2";
        args += "--graphics=dbus";
        args += ("--boot=uefi=%s,cdrom,hd,menu=on").printf (use_uefi ? "on" : "off");

        /* Let virt-install do the Osinfo Os detection and fallback to linux2022. */
        args += "--osinfo";
        args += "detect=on,name=" + os.get_short_id ();

        return args;
    }
}

public errordomain Boxes.VMCreationError {
    FAILED_TO_SPAWN_VIRT_INSTALL,
    FAILED_TO_GET_SOURCE_MEDIA_PATH,
}
