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
    public string domain_name {
        owned get {
            return title.down ().replace (" ", "-");
        }
    }

    public bool use_uefi;

    public VMCreator (Virt.SourceMedia source_media) {
        this.source_media = source_media;

        os = source_media.get_os ();
        title = os.get_name ();
        load_recommended_resources ();
    }

    private void load_recommended_resources () {
        Osinfo.ResourcesList resources_list = os.get_recommended_resources ();
        var resources = resources_list.get_nth (0) as Osinfo.Resources;

        ram_memory = resources.ram;
        disk_size = resources.storage;
    }

    public async GVirConfig.Domain create_domain_config () throws Boxes.VMCreationError {
        var resources  = new Virt.Resources () {
            memory = ram_memory,
            disk = disk_size,
        };

        var base_config = new Virt.BaseConfig (domain_name,
                                               title,
                                               os,
                                               resources,
                                               use_uefi,
                                               source_media);
        return base_config.domain;
    }
}

public errordomain Boxes.VMCreationError {
    FAILED_TO_CREATE_DOMAIN,
    FAILED_TO_CREATE_STORAGE_VOLUME,
    FAILED_TO_SPAWN_VIRT_INSTALL,
    FAILED_TO_GET_SOURCE_MEDIA_PATH,
}
