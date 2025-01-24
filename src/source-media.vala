/* source-media.vala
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
 * SourceFile represents a file in the disk that can be used to create a VM.
 *
 * A SourceFile can be an installation source (such as a bootable iso file)
 * or an existing VM disk file (qcow2, raw, etc...)
 *
 */
private class Boxes.SourceMedia: GLib.Object {
    private GLib.File file;

    private const string[] installer_media_content_types = {
        "application/x-cd-image",
    };
    private const string[] disk_media_content_types = {
        "application/x-qemu-disk",
        "application/x-raw-disk-image",
    };

    public bool is_supported {
        get {
            return is_installer_media || is_disk_media;
        }
    }

    public bool is_installer_media {
        get {
            return media_matches_content_type (true);
        }
    }

    public bool is_disk_media {
        get {
            return media_matches_content_type (false);
        }
    }

    public SourceMedia (GLib.File file) {
        this.file = file;
    }

    public string get_path () {
        return file.get_path ();
    }

    private bool media_matches_content_type (bool installed) {
        var content_types = installed ? installer_media_content_types : disk_media_content_types;
        foreach (var content_type in content_types) {
            try {
                FileInfo info = file.query_info ("standard::content-type,standard::fast-content-type", 0);

                if (ContentType.is_a (info.get_content_type (), content_type) ||
                    ContentType.is_a (info.get_attribute_string ("standard::fast-content-type"), content_type)) {

                    return true;
                }
            } catch (GLib.Error error) {
                warning ("Unable to query content type for '%s': %s", file.get_path (), error.message);
            }
        }

        return false;
    }
}
