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

/*
 * LibvirtBroker manages our connection with libvirt.
 *
 */
private class Boxes.VMCreator: GLib.Object {
    public GLib.File? source_file { get; set; }

    private bool source_file_is_installer_media {
        get {
            const string[] installer_media_content_types = {
                "application/x-cd-image",
            };

            if (source_file == null)
                return false;

            try {
                FileInfo info = source_file.query_info ("standard::content-type,standard::fast-content-type", 0);

                return ContentType.is_a (info.get_content_type (), installer_media_content_types[0]) ||
                       ContentType.is_a (info.get_attribute_string ("standard::fast-content-type"), installer_media_content_types[0]);
            } catch (GLib.Error error) {
                warning ("Unable to query content type for '%s': %s", source_file.get_path (), error.message);
            }

            return false;
        }
    }

    public async void create () throws GLib.Error {
        string[] args = build_args ();

        if (source_file_is_installer_media) {
            debug ("Source media is an installer media. Booting from installation cdroom...");

            args += "--cdrom=" + source_file.get_path ();
        } else {
            debug ("Source media is a VM. Starting import...");

            args += "--import";
            args += ("--disk=%s,bus=sata").printf (source_file.get_path ());
        }

        yield run_virt_install (args);
    }

    private async void run_virt_install (string[] args) {
        if (!Process.spawn_async (null, args, null, SpawnFlags.SEARCH_PATH, null, null)) {
            //throw new GLib.Error
            warning ("Failed to launch virt-install with: %s", string.join (" ", args));
        }
    }

    private string[] build_args () {
        string[] args = {};

        args += "virt-install";
        args += "--connect=qemu:///session";
        args += "--name=test-guest2";
        args += "--memory=2048";
        args += "--vcpus=2";
        args += "--os-variant=fedora40";
        args += "--graphics=dbus";

        return args;
    }
}
