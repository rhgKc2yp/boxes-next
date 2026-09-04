/* machine-creator-dialog.vala
 *
 * Copyright 2025 Red Hat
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
 * Dialog for creating a new box.
 *
 * It allows for setting properties such as the name, operating system, memory,
 * maximum disk size, and preferred firmware, before creating a virtual machine.
 *
 * Selecting a good {@link Osinfo.Os} is essential for the optimal performance of
 * the virtual machine. When Libosinfo fails to detect the operating system of
 * a bootable media, we rely on the user selecting the best option.
 *
 * A {@link UI.MachineCreatorDialog} is created with a {@link Virt.SourceMedia} which it uses to
 * initialise its {@link Virt.MachineCreator} object.
 *
 * The widget properties in this dialog are bound to {@link Virt.MachineCreator}
 * properties.
 */
[GtkTemplate (ui = "/org/gnome/Boxes/creator/machine-creator-dialog.ui")]
public class UI.MachineCreatorDialog : Adw.Dialog {
    private Virt.MachineCreator vm_creator;

    [GtkChild]
    private unowned Adw.NavigationView navigation;

    /**
     * The virtual machine human readable title displayed on the user interface.
     */
    [GtkChild]
    protected unowned Adw.EntryRow name_row;
    [GtkChild]
    private unowned Gtk.Label name_error_label;

    [GtkChild]
    protected unowned Adw.PreferencesGroup resources_group;
    [GtkChild]
    protected unowned UI.RamRow ram_row;
    /*
     * The disk row is created at runtime because there are two types, one for
     * internal disks (that can be resized) and one for external (can't be resized).
     */
    protected UI.DiskRow disk_row;

    /**
     * Opens {@link UI.OsSelectionPage}.
     */
    [GtkChild]
    protected unowned UI.OsRow os_row;

    /**
     * Calls {@link Virt.Broker.create_vm} with the chosen user preferences.
     */
    [GtkChild]
    protected unowned Gtk.Button create_button;

    /**
     * Allows choosing between UEFI (preferred) and BIOS (legacy) firmware.
     */
    [GtkChild]
    protected unowned Adw.ToggleGroup firmware_toggle_group;

    public MachineCreatorDialog (Virt.SourceMedia source_media) {
        vm_creator = new Virt.MachineCreator (source_media);

        name_row.text = suggest_initial_title (vm_creator.title, source_media);

        vm_creator.bind_property ("ram-memory", ram_row, "value",
                                  GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

        os_row.os = vm_creator.os;
        setup_disk_row (source_media);
    }

    private void setup_disk_row (Virt.SourceMedia source_media) {
        if (source_media.is_installer_media) {
            disk_row = new UI.DiskRow ();
            resources_group.add (disk_row);
            vm_creator.bind_property ("disk-size", disk_row, "value",
                                      GLib.BindingFlags.BIDIRECTIONAL | GLib.BindingFlags.SYNC_CREATE);

            return;
        }

        var external_disk_row = new Adw.ActionRow () {
            title = _("Disk Image"),
            subtitle = Path.get_basename (source_media.get_path ()),
        };
        var button = new Gtk.MenuButton () {
            icon_name = "info-outline-symbolic",
            valign = Gtk.Align.CENTER,
        };
        button.popover = new Gtk.Popover () {
            child = new Gtk.Label (
                _("Disk images can be resized in the virtual machine’s <b>Properties</b> after creation.")) {
                use_markup = true,
                wrap = true,
                lines = 3,
                max_width_chars = 30,
                margin_start = 6,
                margin_top = 6,
                margin_end = 6,
                margin_bottom = 6,
            },
        };
        button.add_css_class ("flat");
        external_disk_row.add_suffix (button);

        resources_group.add (external_disk_row);
    }

    [GtkCallback]
    private async void create () {
        vm_creator.use_uefi = firmware_toggle_group.get_active_name () == "uefi";
        create_button.visible = sensitive = false;

        try {
            yield Virt.Broker.get_default ().create_vm (vm_creator);
        } catch (Virt.VMCreationError error) {
            warning ("Failed to create virtual machine: %s", error.message);

            var error_page = new UI.ErrorPage () {
                title = _("Failed to create virtual machine"),
                description = error.message,
            };
            navigation.push (error_page);
            // TODO: propagate this error to the UI
            create_button.visible = sensitive = true;
        }

        force_close ();
    }

    [GtkCallback]
    private void on_os_selected (Osinfo.Os os) {
        vm_creator.os = os_row.os = os;

        navigation.pop ();
    }

    [GtkCallback]
    private void validate_machine_title () {
        bool name_is_empty = name_row.text.length == 0;
        create_button.sensitive = !name_is_empty;
        name_error_label.visible = name_is_empty;
        if (name_is_empty) {
            name_error_label.label = _("Box names cannot be empty.");
            return;
        }

        vm_creator.title = name_row.text.chomp ();

        bool duplicate = title_exists (vm_creator.title);
        create_button.sensitive = !duplicate;
        name_error_label.visible = duplicate;
        if (duplicate)
            name_error_label.label = _("A box with this title already exists.");

        var broker = Virt.Broker.get_default ();
        vm_creator.domain_name = broker.create_unique_domain_name (vm_creator.title.down ().replace (" ", "-"));
    }

    private bool title_exists (string title) {
        bool exists = false;

        Virt.Broker.get_default ().foreach_machine ((machine) => {
            if (machine.info.title == title)
                exists = true;
        });

        return exists;
    }

    /**
     * Suggests a title for the box being created.
     *
     * Titles are not unique identifiers, but duplicates are rejected by
     * {@link validate_machine_title} because they make boxes hard to tell
     * apart. So the initial suggestion appends " (2)", " (3)", etc. until it
     * finds a free one, sparing the user an error they'd have to type their
     * way out of.
     */
    private string suggest_initial_title (string detected_title, Virt.SourceMedia source_media) {
        /* Unknown OSes default to 'Generic Linux 2024'. Let's fallback to
         * the source media filename when that happens. */
        string base_title = detected_title == "Generic Linux 2024" ?
        Path.get_basename (source_media.get_path ()) : detected_title;

        if (!title_exists (base_title))
            return base_title;

        uint conflict = 2;
        string title = "%s (%u)".printf (base_title, conflict);
        while (title_exists (title))
            title = "%s (%u)".printf (base_title, ++conflict);

        return title;
    }
}
