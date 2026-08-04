/* collection-page.vala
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
 * Grid page listing the user’s virtual machines.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/collection-page.ui")]
public class UI.CollectionPage : Adw.NavigationPage {
    [GtkChild]
    private unowned Gtk.GridView grid_view;
    [GtkChild]
    private unowned Gtk.NoSelection selection;
    [GtkChild]
    private unowned Gtk.Stack stack;
    [GtkChild]
    private unowned Adw.StatusPage empty_state;
    [GtkChild]
    private unowned Gtk.SearchEntry search_entry;

    public Virt.Machine selected_item { get; set; }

    private weak GLib.Settings? settings;
    private GLib.ListStore? store;
    private Gtk.CustomFilter search_filter;

    construct {
        empty_state.icon_name = Config.APPLICATION_ID + "-symbolic";
    }

    public CollectionPage (GLib.Settings? settings) {
        this.settings = settings;

        sort_criteria = "last-access";
        string direction = "ascending";
        if (settings != null) {
            sort_criteria = settings.get_string ("sort-criteria") ?? "last-access";
            direction = settings.get_string ("sort-direction") ?? "ascending";
        }
        sort_ascending = direction == "ascending";

        var action_group = new GLib.SimpleActionGroup ();
        var sort_action = new GLib.SimpleAction.stateful ("set-sort-criteria",
                                                           new GLib.VariantType ("s"),
                                                           new GLib.Variant.string (sort_criteria));
        sort_action.activate.connect (set_sort_criteria);
        action_group.add_action (sort_action);

        var direction_action = new GLib.SimpleAction.stateful ("set-sort-direction",
                                                                new GLib.VariantType ("s"),
                                                                new GLib.Variant.string (direction));
        direction_action.activate.connect (set_sort_direction);
        action_group.add_action (direction_action);

        var search_action = new GLib.SimpleAction.stateful ("search", null, new GLib.Variant.boolean (false));
        search_action.activate.connect (() => {
            bool state = search_action.get_state ().get_boolean ();
            search_action.set_state (new GLib.Variant.boolean (!state));
        });
        action_group.add_action (search_action);

        insert_action_group ("collection", action_group);
    }

    [GtkCallback]
    private async void on_add_button_clicked () {
        var chooser = new Gtk.FileDialog () {
            title = _("Create Virtual Machine"),
            modal = true,
        };

        var filter = new Gtk.FileFilter ();
        chooser.set_default_filter (filter);
        foreach (string mime_type in Virt.SourceMedia.INSTALLER_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);
        foreach (string mime_type in Virt.SourceMedia.DISK_MEDIA_CONTENT_TYPES)
            filter.add_mime_type (mime_type);

        GLib.File? file = null;
        try {
            file = yield chooser.open (Boxes.app.active_window,
                                       Boxes.app.cancellable);
        } catch (GLib.FileError error) {
            critical ("Failed to create virtual machine: %s", error.message);
            return;
        } catch (GLib.Error error) {
            /* User dismissed the file dialog */
            return;
        }

        var window = Boxes.app.active_window as UI.Window;
        window.show_machine_creator_dialog (file);
    }

    [GtkCallback]
    private void on_item_activated (uint position) {
        var new_selection = get_machine (position);
        if (this.selected_item == new_selection)
            this.notify_property ("selected-item");
        else
            this.selected_item = new_selection;
    }

    public void set_model (GLib.ListModel? model) {
        this.store = model as GLib.ListStore;

        search_filter = new Gtk.CustomFilter ((item) => {
            string search_text = search_entry.get_text ().down ();
            if (search_text.length == 0)
                return true;

            var machine = item as Virt.Machine;
            string name = machine.name.down ();
            foreach (string word in search_text.split (" ")) {
                if (word.length > 0 && !name.contains (word))
                    return false;
            }
            return true;
        });

        var filter_model = new Gtk.FilterListModel (model, search_filter);
        this.selection.set_model (filter_model);
        sort ();

        store.items_changed.connect (on_items_changed);

        set_visible_page ();
    }

    private void on_items_changed (uint position, uint removed, uint added) {
        if (added > 0 && removed == 0) {
            selected_item  = get_machine (position);

            sort ();
        }

        set_visible_page ();
    }

    private void set_visible_page () {
        uint n_items = selection.model.get_n_items ();
        bool search_active = search_entry.get_text ().length > 0;

        if (n_items == 0 && search_active)
            stack.set_visible_child_name ("no-results");
        else if (n_items == 0)
            stack.set_visible_child_name ("empty-state");
        else {
            stack.set_visible_child_name ("collection-view");
            if (n_items < 3)
                grid_view.max_columns = (int) n_items;
            else
                grid_view.max_columns = 3;
        }
    }

    private Virt.Machine get_machine (uint position) {
        var model = selection.get_model ();
        return model.get_item (position) as Virt.Machine;
    }

    private bool sort_ascending = true;
    private string sort_criteria = "last-access";
    private void set_sort_direction (GLib.SimpleAction action, Variant? param) {
        string direction = param.get_string ();
        sort_ascending = direction == "ascending";
        action.set_state (param);
        if (settings != null)
            settings.set_string ("sort-direction", direction);

        sort ();
    }

    private void set_sort_criteria (GLib.SimpleAction action, Variant? param) {
        sort_criteria = param.get_string ();
        action.set_state (param);
        if (settings != null)
            settings.set_string ("sort-criteria", sort_criteria);

        sort ();
    }

    private void sort () {
        var model = store;
        model.sort ((a, b) => {
            var machine_a = a as Virt.Machine;
            var machine_b = b as Virt.Machine;

            return machine_a.compare (machine_b, sort_criteria, sort_ascending);
        });
    }

    public void toggle_search () {
        activate_action ("collection.search", null);
    }

    [GtkCallback]
    private void on_search_changed () {
        search_filter.changed (Gtk.FilterChange.DIFFERENT);
        set_visible_page ();
    }
}

/**
 * It is the top level menu that handles the app and window actions
 */
[GtkTemplate (ui = "/org/gnome/Boxes/global-menu.ui")]
public class UI.GlobalMenu : Adw.Bin {
}
