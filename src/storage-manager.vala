/* storage-manager.vala
 *
 * Copyright 2026 Felipe Borges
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

public class Virt.StorageManager: GLib.Object {
    private GVir.Connection connection;

    private const string POOL_NAME = "images";
    private GVir.StoragePool? pool;

    public StorageManager (GVir.Connection connection) {
        this.connection = connection;
    }

    public async void ensure_storage_pool (GLib.Cancellable cancellable) throws GLib.Error {
        yield connection.fetch_storage_pools_async (cancellable);

        pool = connection.find_storage_pool_by_name (POOL_NAME);
        if (pool == null) {
            /* If there's no $POOL_NAME storage pool, we need to create one. */
            pool = yield create_storage_pool ();
        }

        if (pool.get_info ().state == GVir.StoragePoolState.INACTIVE)
            yield pool.start_async (0, cancellable);

        yield pool.refresh_async (cancellable);
        pool.set_autostart (true);
    }

    public GVir.StorageVol create_volume (string domain_name, uint64 disk_size) throws GLib.Error {
        var volume = new GVirConfig.StorageVol ();
        volume.set_name (domain_name);
        volume.set_capacity (disk_size);

        var target = new GVirConfig.StorageVolTarget ();
        target.set_format ("qcow2");
        target.set_compat ("1.1");

        target.set_permissions (get_storage_permissions ());
        volume.set_target (target);

        return pool.create_volume (volume);
    }

    public void delete_volume (string domain_name) throws GLib.Error {
        GVir.StorageVol? volume = pool.get_volume (domain_name);

        if (volume == null) {
            debug ("Domain not found in pool, likely the storage is not managed by us");
            return;
        }

        volume.delete (0);
    }

    private async GVir.StoragePool create_storage_pool () throws GLib.Error {
        string pool_path = Boxes.get_disk_path ();

        var pool_config = new GVirConfig.StoragePool ();
        pool_config.set_pool_type (GVirConfig.StoragePoolType.DIR);
        pool_config.set_name (POOL_NAME);

        var source = new GVirConfig.StoragePoolSource ();
        source.set_directory (pool_path);
        pool_config.set_source (source);

        var target = new GVirConfig.StoragePoolTarget ();
        target.set_path (pool_path);
        target.set_permissions (get_storage_permissions ());
        pool_config.set_target (target);

        GVir.StoragePool pool = connection.create_storage_pool (pool_config, 0);

        yield pool.build_async (0, null);

        return pool;
    }

    public double get_disk_size (string domain_name) {
        try {
            GVir.StorageVol? volume = pool.get_volume (domain_name);
            if (volume == null)
                return 0;

            GVir.StorageVolInfo volume_info = volume.get_info ();

            return (double)volume_info.capacity;
        } catch (GLib.Error error) {
            warning ("Failed to get disk size for '%s': %s", domain_name, error.message);
        }

        return 0;
    }

    public void set_disk_size (string domain_name, uint64 size) {
        try {
            GVir.StorageVol? volume = pool.get_volume (domain_name);
            if (volume == null) {
                return;
            }

            volume.resize (size, GVir.StorageVolResizeFlags.SHRINK);
        } catch (GLib.Error error) {
            warning ("Failed to resize: %s!\n", error.message);
            // FIXME: propagate this to the UI
        }
    }

    public uint64 get_available_storage_space () throws GLib.Error {
        GVir.StoragePoolInfo pool_info = pool.get_info ();

        return pool_info.available;
    }

    private GVirConfig.StoragePermissions get_storage_permissions () {
        var permissions = new GVirConfig.StoragePermissions ();
        permissions.set_owner ((uint) Posix.getuid ());
        permissions.set_group ((uint) Posix.getgid ());
        permissions.set_mode (744);

        return permissions;
    }
}
