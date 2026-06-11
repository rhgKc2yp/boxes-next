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

    private string vsock_ssh_command;

    [GtkChild]
    private unowned Adw.EntryRow name_row;

    [GtkChild]
    private unowned Adw.PreferencesGroup memory_group;
    [GtkChild]
    private unowned UI.RamRow ram_row;
    [GtkChild]
    private unowned Adw.ActionRow ssh_cmd_row;
    [GtkChild]
    private unowned Adw.ActionRow cdrom_row;
    [GtkChild]
    private unowned Gtk.Button eject_button;
    [GtkChild]
    private unowned UI.MachineStoragePage storage_page;
    [GtkChild]
    private unowned UI.MachineTroubleshootPage troubleshoot_page;
    [GtkChild]
    private unowned UI.MachineConfigurationPage configuration_page;
    [GtkChild]
    private unowned UI.XMLEditorPage xml_editor_page;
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
        setup_cdrom_device_row ();
        setup_vsock_row ();

        if (machine.info.is_running)
            memory_group.description = _("Changes to the settings below take effect after you restart your box.");

        snapshots_page.set_machine (machine);
        troubleshoot_page.set_machine (machine);
        configuration_page.set_machine (machine);
        xml_editor_page.set_machine (machine);
    }

    private void setup_cdrom_device_row () {
        var path = machine.info.get_cdrom_device_path ();
        eject_button.visible = path != null;

        if (path == null) {
            cdrom_row.set_subtitle (_("Select a disc image…"));
            cdrom_row.set_tooltip_text ("");

            return;
        }

        GLib.File file = GLib.File.new_for_path (path);
        cdrom_row.set_subtitle (file.get_basename ());
        cdrom_row.set_tooltip_text (path);
    }

    [GtkCallback]
    private async void on_select_cdrom_file_clicked () {
        var file_dialog = new Gtk.FileDialog ();

        var filter = new Gtk.FileFilter ();
        file_dialog.set_default_filter (filter);
        foreach (string mime_type in Virt.SourceMedia.INSTALLER_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);
        foreach (string mime_type in Virt.SourceMedia.DISK_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);

        try {
            var file = yield file_dialog.open (Boxes.main_window, null);
            string path = file.get_path ();
            machine.editor.add_cdrom_device (path);

            setup_cdrom_device_row ();
        } catch (GLib.Error error) {
            warning ("Failed to select CDROM device file: %s", error.message);
        }
    }

    [GtkCallback]
    private void on_eject_cdrom_button_clicked_cb () {
        machine.editor.eject_cdrom ();
        setup_cdrom_device_row ();
    }

    private void setup_vsock_row () {
        try {
            vsock_ssh_command = ssh_cmd_row.subtitle = "ssh vsock/%d".printf ((int)machine.info.get_vsock_device_address ());
        } catch (GLib.Error error) {
            ssh_cmd_row.visible = false;
        }
    }

    [GtkCallback]
    private async void launch_ssh_command_in_terminal () {
        try {
            var quoted_command = GLib.Shell.quote (vsock_ssh_command);
            var script = "exec \"${SHELL:-/bin/sh}\" -c %s".printf (quoted_command);
            var command_line = "flatpak-spawn --host xdg-terminal-exec /bin/sh -c %s".printf (GLib.Shell.quote (script));
            var app_info = GLib.AppInfo.create_from_commandline (command_line, null, GLib.AppInfoCreateFlags.NONE);
            app_info.launch (null, null);
        } catch (GLib.Error error) {
            warning ("Failed to launch terminal with SSH command: %s", error.message);
        }
    }

    [GtkCallback]
    private async void copy_ssh_login_command () {
        get_clipboard ().set_text (vsock_ssh_command);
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
