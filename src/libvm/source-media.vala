/* source-media.vala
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
 * Represents a {@link GLib.File} file in the disk that can be used to create a virtual machine
 *
 * A //Virt.SourceFile// object represents an virtual machine creation source,
 * such as a bootable ISO file or a virtual machine disk file (qcow2, raw, etc...)
 *
 * It is responsible for parsing the source file metadata to detect its content-type
 * and operating system.
 *
 * See also [[https://libvirt.org/storage.html]]
 */

public class Virt.SourceMedia: GLib.Object {
    public const string[] INSTALLER_MEDIA_CONTENT_TYPES = {
        "application/x-cd-image",
    };
    public const string[] DISK_MEDIA_CONTENT_TYPES = {
        "application/x-qemu-disk",
        "application/x-raw-disk-image",
    };

    private GLib.File file;
    private string real_path;

    public Osinfo.Os os;
    private Osinfo.List preferred_os_devices {
        owned get {
            return os.get_all_devices (null) as Osinfo.List;
        }
    }

    public bool is_supported {
        get {
            return is_installer_media || is_disk_media;
        }
    }

    /** Whether this is an operating system installation source (for example, .iso) */
    public bool is_installer_media {
        get {
            return media_matches_content_type (true);
        }
    }

    /** Whether this is an existing virtual machine disk with an installed operating system (for example, .qcow2) */
    public bool is_disk_media {
        get {
            return media_matches_content_type (false);
        }
    }

    public bool supports_virtio_disk {
        get {
            return supports ("virtio1.0-block") || supports ("virtio-block");
        }
    }

    public bool supports_virtio_net {
        get {
            return supports ("virtio1.0-net") || supports ("virtio-net");
        }
    }

    public bool prefers_q35 {
        get {
            if (supports ("virtio-net") && !supports ("virtio1.0-net"))
                return false;

            return supports ("qemu-x86-q35");
        }
    }

    public bool requires_secure_boot {
        get {
            return os.id == ("http://microsoft.com/win/11");
        }
    }

    public SourceMedia (GLib.File file) {
        this.file = file;

        os = get_os ();
    }

    public string get_path () {
        if (real_path != null)
            return real_path;

        try {
            real_path = resolve_real_path ();
        } catch (GLib.Error e) {
            real_path = file.get_path () ?? "";
        }
        return real_path;
    }

    private const string ATTRIBUTE_HOST_PATH = "xattr::document-portal.host-path";
    private string resolve_real_path () throws GLib.Error {
        GLib.FileInfo file_info = file.query_info (ATTRIBUTE_HOST_PATH,
                                                   GLib.FileQueryInfoFlags.NONE,
                                                   null);
        string? host_path = file_info.get_attribute_string (ATTRIBUTE_HOST_PATH);
        if (host_path != null)
            return sanitize_host_path (host_path);

        return file.get_path () ?? "";
    }

    /* Early portal versions added a "\\x00" suffix, trim it if present.
     * Based on https://gitlab.gnome.org/GNOME/gnome-text-editor/-/commit/2ed1721
     * See also https://github.com/flatpak/xdg-desktop-portal/pull/1597
     **/
    private string sanitize_host_path (string path) {
        if (path.has_suffix ("\\x00")) {
            return path.substring (0, path.length - 4);
        }

        return path;
    }

    private bool media_matches_content_type (bool installed) {
        var content_types = installed ? INSTALLER_MEDIA_CONTENT_TYPES : DISK_MEDIA_CONTENT_TYPES;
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

    private Osinfo.Os? get_os () {
        Osinfo.Os? os = null;
        Osinfo.Db db = Virt.OsinfoDb.get_default ();

        try {
            if (is_installer_media) {
                Osinfo.Media media = Osinfo.Media.create_from_location (get_path (), null);

                if (media != null && db.identify_media (media))
                    return media.get_os ();
            }
        } catch (GLib.Error error) {
            warning ("Operating system not detected: %s", error.message);

        }

        if (os == null)
            os = db.get_os ("http://libosinfo.org/linux/2024");

        return os;
    }

    private bool supports (string prop_value) {
        var filter = new Osinfo.Filter ();
        filter.add_constraint (Osinfo.DEVICE_PROP_NAME, prop_value);

        var filtered = preferred_os_devices.new_filtered (filter);
        if (filtered.get_length () > 0)
            return filtered.get_nth (0) is Osinfo.Device;

        return false;
    }
}
