/* vm-storage.vala
 *
 * Copyright 2026 Red Hat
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

public class Virt.MachineStorage : GLib.Object {
    private GVir.StorageVol volume;

    public bool is_internal { get; private set; }

    public GLib.File? file {
        owned get {
            try {
                return GLib.File.new_for_path (volume.get_path ());
            } catch (GLib.Error error) {
                warning ("Failed to get storage file %s", error.message);
            }

            return null;
        }
    }

    public string? volume_name {
        owned get {
            if (file == null)
                return null;

            return file.get_basename ();
        }
    }

    public double get_capacity () throws GLib.Error {
        GVir.StorageVolInfo info = volume.get_info ();

        return (double) info.capacity;
    }

    public void set_capacity (double value) throws GLib.Error {
        volume.resize ((uint64) value, GVir.StorageVolResizeFlags.SHRINK);
    }

    public MachineStorage (GVir.StorageVol volume, bool is_internal) {
        this.volume = volume;
        this.is_internal = is_internal;
    }

    public bool is_empty () {
        try {
            var info = file.query_info ("unix::blocks", 0);
            var blocks = info.get_attribute_uint64 ("unix::blocks");

            return (blocks < 82696);
        } catch (GLib.Error error) {
            warning ("Failed to verify that volume is empty: %s", error.message);
        }

        return true;
    }

    public int64 get_used_space () {
        try {
            var info = file.query_info (FileAttribute.STANDARD_SIZE, FileQueryInfoFlags.NONE);

            return info.get_size ();
        } catch (GLib.Error error) {
            warning ("Failed to get the used space of volume: %s", error.message);
        }

        return 0;

    }
}
