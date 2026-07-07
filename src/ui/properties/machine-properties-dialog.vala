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
    private unowned Adw.NavigationSplitView split_view;
    [GtkChild]
    private unowned Adw.Sidebar sidebar;
    [GtkChild]
    private unowned Adw.NavigationView navigation;

    public MachinePropertiesDialog (Virt.Machine machine) {
        this.machine = machine;

        title = machine.info.title;
        bind_property ("title", machine.info, "title", GLib.BindingFlags.DEFAULT);

        on_sidebar_activated_cb ();
    }

    [GtkCallback]
    private void on_sidebar_activated_cb () {
        split_view.show_content = true;

        var item = sidebar.selected_item as UI.PropertiesSidebarItem;

        var page = navigation.find_page (item.page_tag) as UI.BasePropertiesPage;
        page.machine = machine;

        navigation.replace ({ page });
    }

    static construct {
        typeof (PropertiesSidebarItem).ensure ();
        typeof (MachineGeneralPage).ensure ();
        typeof (MachineConfigurationPage).ensure ();
        typeof (MachineDevicesPage).ensure ();
        typeof (MachineNetworkPage).ensure ();
        typeof (SnapshotsPage).ensure ();
        typeof (MachineStoragePage).ensure ();
        typeof (XMLEditorPage).ensure ();
        typeof (MachineTroubleshootPage).ensure ();
    }
}

public class UI.PropertiesSidebarItem : Adw.SidebarItem {
    public string page_tag { get; construct; }
}
