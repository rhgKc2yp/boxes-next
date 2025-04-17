/* properties.vala
 *
 * Copyright 2023 Red Hat, Inc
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
 * This is the dialog where the virtual machine properties can be configured.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/properties.ui")]
public class Boxes.Properties : Adw.Dialog {
    private Virt.Machine machine;

    [GtkChild]
    private unowned Adw.EntryRow name_row;

    [GtkChild]
    private unowned Boxes.RamRow ram_row;
    [GtkChild]
    private unowned Boxes.DiskRow disk_row;

    public Properties (Virt.Machine machine) {
        this.machine = machine;

        machine.bind_property ("title", this, "title", GLib.BindingFlags.DEFAULT | GLib.BindingFlags.SYNC_CREATE);
        machine.bind_property ("title", name_row, "text", GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

        title = machine.title;

        machine.bind_property ("ram_memory", ram_row, "value",
                               GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);
        machine.bind_property ("disk_size", disk_row, "value",
                               GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);
    }
}
