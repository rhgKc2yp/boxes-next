/* collection-item.vala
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
 * Grid page listing the user’s virtual machines.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/collection-item.ui")]
public class UI.CollectionItem : Gtk.Box {
    [GtkChild]
    private Gtk.Label title;
    [GtkChild]
    private Gtk.Label subtitle;

    public CollectionItem (GLib.Object item) {
        var machine = item as Virt.Machine;
        print ("Collection item %s\n", machine.info.title);

        title.label = machine.info.title;
        subtitle.label = machine.info.state;
    }
}
