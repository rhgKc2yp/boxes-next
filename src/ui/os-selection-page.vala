/* os-selection-page.vala
 *
 * Copyright 2025 Red Hat, Inc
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
 * Is the page where users select the ''Osinfo.Os'' for the virtual machine
 * being created.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/os-selection-page.ui")]
public class Boxes.OsSelectionPage : Adw.NavigationPage {
    public signal void os_selected (Osinfo.Os os);

    private Osinfo.Db? osinfo_db;
    private GLib.List<Boxes.OsSearchResult>? search_results;

    [GtkChild]
    private unowned Gtk.ListBox list_box;

    [GtkChild]
    private unowned Gtk.SearchEntry search_entry;

    construct {
        showing.connect (filter_list);
        hiding.connect (() => {
           list_box.remove_all ();
            search_entry.set_text ("");
        });
    }

    private void load_os_list () {
        osinfo_db = Boxes.app.get_osinfo_db ();
        Osinfo.OsList osinfo_os_list = osinfo_db.get_os_list ();

        foreach (var entity in osinfo_os_list.get_elements ()) {
            var os = entity as Osinfo.Os;

            search_results.insert_sorted (new Boxes.OsSearchResult () {
               name = os.name,
               id = os.id,
               release_date = os.get_release_date (),
            }, search_results_sort_func);

            if (os.get_variant_list ().get_length () == 1)
                continue;

            foreach (var variant_entity in os.get_variant_list ().get_elements ()) {
                var variant = variant_entity as Osinfo.OsVariant;
                var search_result = new Boxes.OsSearchResult () {
                    name = variant.name,
                    id = os.id,
                    release_date = os.get_release_date (),
                };

                search_results.insert_sorted (search_result, search_results_sort_func);
            }
        }
    }

    private static int search_results_sort_func (Boxes.OsSearchResult result_a, Boxes.OsSearchResult result_b) {
        if (result_a.release_date == null)
            return -1;
        if (result_b.release_date == null)
            return 1;

        return result_b.release_date.compare (result_a.release_date);
    }

    [GtkCallback]
    private void filter_list () {
        string search_term = search_entry.get_text ();

        if (search_results == null) {
            load_os_list ();
        } else {
            list_box.remove_all ();
        }

        if (search_term == "") {
            list_box.append (new Adw.StatusPage () {
               title = "Search for an Operating System",
               description = "For example, 'Red Hat Enterprise Linux'",
               icon_name = "media-optical-cd-audio-symbolic",
               vexpand = true,
            });
            return;
        }

        int count = 5;
        foreach (var search_result in search_results) {
            if (search_result.name.down ().contains (search_term.down ())) {
                var row = new Boxes.OsRow ();
                row.os = osinfo_db.get_os (search_result.id);
                row.title = search_result.name;

                list_box.append (row);

                if (--count == 0)
                    return;
            }
        }
    }

    [GtkCallback]
    private void on_os_selected_cb () {
        var os_row = list_box.get_selected_row () as Boxes.OsRow;

        os_selected (os_row.os);
    }
}

private class Boxes.OsSearchResult {
    public string name;
    public string id;
    public GLib.Date? release_date;
}
