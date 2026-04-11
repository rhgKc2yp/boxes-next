/* osinfo-db.vala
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

/**
 * Process-wide lazy singleton for the libosinfo database.
 */
public class Virt.OsinfoDb : GLib.Object {
    private static Osinfo.Db? instance;

    public static Osinfo.Db? get_default () {
        if (instance != null)
            return instance;

        var loader = new Osinfo.Loader ();
        try {
            loader.process_default_path ();
        } catch (GLib.Error error) {
            warning ("Failed to load osinfo database: %s", error.message);
            return null;
        }

        instance = loader.get_db ();
        return instance;
    }
}
