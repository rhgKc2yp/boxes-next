/* collection.vala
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
[GtkTemplate (ui = "/org/gnome/Boxes/collection.ui")]
private class Boxes.Collection : Adw.NavigationPage {
    [GtkChild]
    private unowned Gtk.NoSelection selection;

    [GtkChild]
    private unowned Gtk.GridView grid_view;

    public Boxes.Machine selected_item { get; set; }

    [GtkCallback]
    private async void on_add_button_clicked () {
        yield Application.controller.create_vm ();
    }

    [GtkCallback]
    private void on_item_activated (uint position) {
        var new_selection = this.selection.get_model ().get_item (position) as Boxes.Machine;
        if (this.selected_item == new_selection)
            this.notify_property ("selected-item");
        else
            this.selected_item = new_selection;
    }

    public void set_model (GLib.ListModel? model) {
        this.selection.set_model (model);
    }
}
