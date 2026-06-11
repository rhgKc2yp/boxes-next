/* machine-properties-dialog.vala
 *
 * Copyright 2023 Red Hat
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
 * Dialog for configuring an existing virtual machine.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/properties/machine-properties-dialog.ui")]
public class UI.MachinePropertiesDialog : Adw.Dialog {
    private Virt.Machine machine;

    [GtkChild]
    private unowned Adw.EntryRow name_row;

    [GtkChild]
    private unowned Adw.PreferencesGroup memory_group;
    [GtkChild]
    private unowned UI.RamRow ram_row;
    [GtkChild]
    private unowned UI.MachineStoragePage storage_page;
    [GtkChild]
    private unowned UI.MachineTroubleshootPage troubleshoot_page;
    [GtkChild]
    private unowned UI.MachineConfigurationPage configuration_page;
    [GtkChild]
    private unowned UI.XMLEditorPage xml_editor_page;
    [GtkChild]
    private unowned UI.MachineSharesPage shares_page;
    [GtkChild]
    private unowned UI.SnapshotsPage snapshots_page;

    [GtkChild]
    private unowned Adw.Sidebar sidebar;
    [GtkChild]
    private unowned Adw.NavigationView navigation;

    public MachinePropertiesDialog (Virt.Machine machine) {
        this.machine = machine;

        title = machine.info.title;
        bind_property ("title", machine.info, "title", GLib.BindingFlags.DEFAULT);

        name_row.text = machine.info.title;
        name_row.bind_property ("text", machine.info, "title", GLib.BindingFlags.DEFAULT);

        ram_row.value = machine.info.ram_memory;
        ram_row.bind_property ("value", machine.info, "ram-memory", GLib.BindingFlags.DEFAULT);

        setup ();
        configuration_page.changed.connect (setup);
    }

    private void setup () {
        storage_page.set_machine (machine);

        if (machine.info.is_running)
            memory_group.description = _("Changes to the settings below take effect after you restart your box.");

        snapshots_page.set_machine (machine);
        shares_page.set_machine (machine);
        troubleshoot_page.set_machine (machine);
        configuration_page.set_machine (machine);
        xml_editor_page.set_machine (machine);
    }

    [GtkCallback]
    private void on_sidebar_activated_cb () {
        var item = sidebar.selected_item as UI.PropertiesSidebarItem;

        Adw.NavigationPage page = navigation.find_page (item.page_tag);
        navigation.replace ({ page });
    }

    static construct {
        typeof (PropertiesSidebarItem).ensure ();
    }
}

public class UI.PropertiesSidebarItem : Adw.SidebarItem {
    public string page_tag { get; construct; }
}
