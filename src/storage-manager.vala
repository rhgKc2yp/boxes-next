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

    private const string POOL_NAME = "default";
    private GVir.StoragePool? pool;

    public StorageManager (GVir.Connection connection) {
        this.connection = connection;
    }

    public async void ensure_storage_pool (GLib.Cancellable cancellable) throws GLib.Error {
        yield connection.fetch_storage_pools_async (cancellable);

        pool = connection.find_storage_pool_by_name (POOL_NAME);
        if (pool == null) {
            /* If there's no $POOL_NAME storage pool, we need to create one. */
            pool = yield create_storage_pool (POOL_NAME, Boxes.get_disk_path ());
        }

        yield start_storage_pool (pool, cancellable);
    }

    private async void start_storage_pool (GVir.StoragePool pool, GLib.Cancellable? cancellable = null) throws GLib.Error {
        if (pool.get_info ().state == GVir.StoragePoolState.INACTIVE)
            yield pool.start_async (0, cancellable);

        yield pool.refresh_async (cancellable);
        pool.set_autostart (true);
    }

    public async void ensure_external_storage_pool (Virt.VMCreator vm_creator, GLib.Cancellable? cancellable) throws GLib.Error {
        string disk_path = vm_creator.source_media.get_path ();

        string volume_name = Path.get_basename (disk_path);
        string dir_name = Path.get_dirname (disk_path);
        string pool_name = encode_pool_name (dir_name);

        GVir.StoragePool? external_pool = connection.find_storage_pool_by_name (pool_name);
        if (external_pool == null)
            external_pool = yield create_storage_pool (pool_name, dir_name);

        yield start_storage_pool (external_pool);

        GVir.StorageVol? volume = external_pool.get_volume (get_volume_name (volume_name));
        if (volume == null)
            return;

        volume.resize ((uint64)vm_creator.disk_size, GVir.StorageVolResizeFlags.SHRINK);
    }

    public GVir.StorageVol create_volume (Virt.VMCreator vm_creator) throws GLib.Error {
        var volume = new GVirConfig.StorageVol ();
        volume.set_name (get_volume_name (vm_creator.domain_name));
        volume.set_capacity ((uint64)vm_creator.disk_size);

        var target = new GVirConfig.StorageVolTarget ();
        target.set_format ("qcow2");
        target.set_compat ("1.1");

        target.set_permissions (get_storage_permissions ());
        volume.set_target (target);

        return pool.create_volume (volume);
    }

    public bool is_volume_internal (string domain_name) {
        return pool.get_volume (get_volume_name (domain_name)) != null;
    }

    public void delete_volume (string domain_name) throws GLib.Error {
        GVir.StorageVol? volume = pool.get_volume (get_volume_name (domain_name));

        if (volume == null) {
            debug ("Domain not found in pool, likely the storage is not managed by us");
            return;
        }

        volume.delete (0);
    }

    private async GVir.StoragePool create_storage_pool (string pool_name, string pool_path) throws GLib.Error {
        var pool_config = new GVirConfig.StoragePool ();
        pool_config.set_pool_type (GVirConfig.StoragePoolType.DIR);
        pool_config.set_name (pool_name);

        var target = new GVirConfig.StoragePoolTarget ();
        target.set_path (pool_path);
        target.set_permissions (get_storage_permissions ());
        pool_config.set_target (target);

        GVir.StoragePool pool = connection.create_storage_pool (pool_config, 0);

        yield pool.build_async (0, null);

        return pool;
    }

    public double get_disk_size (GVir.Domain domain) {
        string domain_name = domain.get_name ();

        try {
            GVir.StorageVol? volume = pool.get_volume (get_volume_name (domain_name));
            if (volume == null) {
                return get_external_disk_size (domain);
            }

            GVir.StorageVolInfo volume_info = volume.get_info ();

            return (double)volume_info.capacity;
        } catch (GLib.Error error) {
            warning ("Failed to get disk size for '%s': %s", domain_name, error.message);
        }

        return 0;
    }

    private double get_external_disk_size (GVir.Domain domain) throws GLib.Error {
        GVir.StorageVol volume = get_external_volume (domain);
        GVir.StorageVolInfo? vol_info = volume.get_info ();
        return (double) vol_info.capacity;
    }

    public void set_disk_size (GVir.Domain domain, uint64 size) {
        string domain_name = domain.get_name ();
        try {
            GVir.StorageVol? volume = pool.get_volume (get_volume_name (domain_name));
            if (volume == null) {
                volume = get_external_volume (domain);
            }

            volume.resize (size, GVir.StorageVolResizeFlags.SHRINK);
        } catch (GLib.Error error) {
            warning ("Failed to resize: %s!\n", error.message);
            // FIXME: propagate this to the UI
        }
    }

    private GVir.StorageVol? get_external_volume (GVir.Domain domain) {
        GVirConfig.Domain domain_config = domain.get_config (0);
        GVirConfig.DomainDisk? disk = null;

        foreach (var device in domain_config.get_devices ()) {
            if (device is GVirConfig.DomainDisk) {
                disk = device as GVirConfig.DomainDisk;
                break;
            }
        }

        string disk_path = disk.get_source ();
        string dir_name = Path.get_dirname (disk_path);
        string pool_name = encode_pool_name (dir_name);
        string disk_name = Path.get_basename (disk_path);

        var external_pool = connection.find_storage_pool_by_name (pool_name);
        external_pool.refresh ();

        return external_pool.get_volume (disk_name);
    }

    public uint64 get_available_storage_space () throws GLib.Error {
        GVir.StoragePoolInfo pool_info = pool.get_info ();

        return pool_info.available;
    }

    private string encode_pool_name (string pool_path) {
        return GLib.Checksum.compute_for_string (GLib.ChecksumType.SHA256, pool_path, pool_path.length);
    }

    private static string get_volume_name (string domain_name) {
        return domain_name + ".qcow2";
    }

    private GVirConfig.StoragePermissions get_storage_permissions () {
        var permissions = new GVirConfig.StoragePermissions ();
        permissions.set_owner ((uint) Posix.getuid ());
        permissions.set_group ((uint) Posix.getgid ());
        permissions.set_mode (744);

        return permissions;
    }
}
