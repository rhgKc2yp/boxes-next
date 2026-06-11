/* general-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/general-page.ui")]
public class UI.MachineGeneralPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned Adw.EntryRow name_row;

    [GtkChild]
    private unowned Adw.PreferencesGroup memory_group;
    [GtkChild]
    private unowned UI.RamRow ram_row;

    public void set_machine (Virt.Machine machine) {
        this.machine = machine;

        if (machine.info.is_running)
            memory_group.description = _("Changes to the settings below take effect after you restart your box.");

        name_row.text = machine.info.title;
        name_row.bind_property ("text", machine.info, "title", GLib.BindingFlags.DEFAULT);

        ram_row.value = machine.info.ram_memory;
        ram_row.bind_property ("value", machine.info, "ram-memory", GLib.BindingFlags.DEFAULT);
    }
}
