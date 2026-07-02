/* storage-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/storage-page.ui")]
public class UI.MachineStoragePage : UI.BasePropertiesPage {
    private Virt.MachineStorage machine_storage;

    [GtkChild]
    private unowned UI.RamRow ram_row;

    private int64 used_space;
    private double max_storage;
    private Gtk.Adjustment adjustment;
    private ulong adjustment_value_handler;

    public bool changed {
        get {
            if (machine_storage == null)
                return false;
            try {
                return adjustment.value != machine_storage.get_capacity ();
            } catch (GLib.Error e) {
                return false;
            }
        }
    }

    [GtkChild]
    private unowned Gtk.Scale disk_scale;
    [GtkChild]
    private unowned Gtk.LevelBar used_level;

    [GtkChild]
    private unowned UI.DiskRow max_storage_row;
    [GtkChild]
    private unowned Gtk.Label used_space_label;
    [GtkChild]
    private unowned Gtk.Label available_space_label;

    construct {
        adjustment = max_storage_row.get_adjustment ();
        adjustment_value_handler = adjustment.notify["value"].connect (on_max_disk_size_changed);

        /* Reset page when "hiding" so that uncompleted resize operations aren't left behind. */
        hiding.connect (setup_page);

        needs_shutdown = true;
    }

    public override void setup_page () {
        machine_storage = machine.storage;

        ram_row.value = machine.info.ram_memory;
        ram_row.bind_property ("value", machine.info, "ram-memory", GLib.BindingFlags.DEFAULT);

        var host = Virt.Broker.get_default ().host_resources;
        used_space = machine_storage.get_used_space ();
        max_storage = (double) host.disk;
        used_level.set_value ((double) used_space / (double) host.disk);

        disk_scale.set_adjustment (adjustment);
        available_space_label.label = GLib.format_size (host.disk, GLib.FormatSizeFlags.IEC_UNITS);
        used_space_label.label = GLib.format_size (used_space, GLib.FormatSizeFlags.IEC_UNITS);

        max_storage_row.set_range (0, max_storage);
        GLib.SignalHandler.block (adjustment, adjustment_value_handler);
        try {
            max_storage_row.value = clamp_to_host_limits (machine_storage.get_capacity ());
        } catch (GLib.Error error) {
            warning ("Failed to get machine storage capacity: %s", error.message);
        } finally {
            GLib.SignalHandler.unblock (adjustment, adjustment_value_handler);
        }
        on_max_disk_size_changed ();
    }

    [GtkCallback]
    private void on_resize_button_activated_cb () {
        try {
            machine_storage.set_capacity (adjustment.value);
            notify_property ("changed");
        } catch (GLib.Error error) {
            warning ("Failed to resize disk: %s", error.message);
        }
    }

    private int64 round_to_step_increment (double value) {
        int64 step = (int64) adjustment.step_increment;
        return ((int64) (value / step + 0.5)) * step;
    }

    private void on_max_disk_size_changed () {
        double v = adjustment.value;
        int64 rounded = round_to_step_increment (v);

        if (rounded < used_space || rounded > (int64) max_storage) {
            rounded = (int64) clamp_to_host_limits (rounded);
        }

        if ((int64) v != rounded) {
            GLib.SignalHandler.block (adjustment, adjustment_value_handler);
            adjustment.value = rounded;
            GLib.SignalHandler.unblock (adjustment, adjustment_value_handler);
        }

        notify_property ("changed");
    }

    private double clamp_to_host_limits (double capacity) {
        double min_v = (double) used_space;
        if (capacity < min_v)
            return min_v;

        if (capacity > max_storage)
            return max_storage;

        return capacity;
    }

    /* Prevent scroll events from accidentally resizing the disk. */
    [GtkCallback]
    private bool on_disk_size_scroll_event (Gtk.EventControllerScroll controller, double dx, double dy) {
        return true;
    }

    [GtkCallback]
    private void open_help_for_page () {
        open_help ("vm-storage");
    }
}
