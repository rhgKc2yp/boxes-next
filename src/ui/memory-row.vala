/* memory-row.vala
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
 * The base class for {@link UI.RamRow} and {@link UI.DiskRow}.
 *
 * Handles size format parsing.
 */
[GtkTemplate (ui = "/org/gnome/Boxes/memory-row.ui")]
public abstract class UI.MemoryRow : Adw.ActionRow {
    [GtkChild]
    protected unowned Gtk.SpinButton spin_button;

    public double value { get; set; }
    public Gtk.Adjustment adjustment {
        get { return spin_button.get_adjustment (); }
    }
    protected GLib.FormatSizeFlags format_size_flags = GLib.FormatSizeFlags.IEC_UNITS;

    construct {
        spin_button.bind_property ("value", this, "value", GLib.BindingFlags.BIDIRECTIONAL);

        adjustment.step_increment = (int64)Osinfo.GIBIBYTES;
        adjustment.page_increment = (int64)Osinfo.GIBIBYTES;
    }

    public void set_range (double min, double max) {
        spin_button.set_range (min, max);
    }

    [GtkCallback]
    private bool on_memory_row_output (Gtk.SpinButton spin_button) {
        var current_value = (uint64)spin_button.get_value ();
        spin_button.text = GLib.format_size (current_value, format_size_flags);

        return true;
    }

    [GtkCallback]
    private int on_memory_row_input (Gtk.SpinButton spin_button, out double new_value) {
        var current_value = (uint64)spin_button.get_value ();
        new_value = current_value;

        string? text = spin_button.get_text ();
        if (text == null)
            return 1;

        // HACK: some locales will use commas, causing double.parse to fail
        double user_input_value = double.parse (text.replace (",","."));
        if (user_input_value == 0)
             return 1;

        int64 iec_unit = parse_iec_unit (text);
        new_value = user_input_value * iec_unit;

        return 1;
    }

    private int64 parse_iec_unit (string? text) {
        if (text.contains ("KiB"))
            return Osinfo.KIBIBYTES;
        else if (text.contains ("MiB"))
            return Osinfo.MEBIBYTES;
        else if (text.contains ("GiB"))
            return Osinfo.GIBIBYTES;
        else if (text.contains ("KB"))
            return 1000;
        else if (text.contains ("MB"))
            return 1000000;
        else if (text.contains ("GB"))
            return 1000000000;

        if (format_size_flags == GLib.FormatSizeFlags.IEC_UNITS)
            return Osinfo.GIBIBYTES;

        return 1000000000;
    }
}

/**
 * Uses {@link Virt.Resources} to query for the maximum memory ram available.
 */
public class UI.RamRow : UI.MemoryRow {
    construct {
        Virt.Resources host = Virt.Broker.get_default ().host_resources;

        uint64 max_ram = host.memory * Osinfo.KIBIBYTES;
        uint64 min_ram = 64 * Osinfo.MEBIBYTES;
        set_range (min_ram, max_ram);

        title = _("RAM");
    }
}

/**
 * Uses {@link Virt.Resources} to cap the maximum disk size to the available disk space.
 */
public class UI.DiskRow : UI.MemoryRow {
    construct {
        Virt.Resources host = Virt.Broker.get_default ().host_resources;

        uint64 available_disk_space = host.disk;
        adjustment.step_increment = 1000000000;
        adjustment.page_increment = 10000000000;
        format_size_flags = GLib.FormatSizeFlags.DEFAULT;
        set_range (0, available_disk_space);

        title = _("Max Disk Size");
    }

}
