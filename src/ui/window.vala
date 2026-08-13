/* window.vala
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
 * A window wraps the toplevel widgets, such as the {@link UI.CollectionPage} and {@link UI.DisplayPage}.
 *
 * Only the first {@link UI.Window} instance shows the {@link UI.CollectionPage}.
 * Additional window instances are for the "Open in a new window" use-case,
 * which packs a {@link UI.DisplayPage} and no "go back" button.
 */
[GtkTemplate (ui = "/org/gnome/Boxes/window.ui")]
public class UI.Window : Adw.ApplicationWindow {
    [GtkChild]
    private unowned Adw.NavigationView navigation;
    public UI.CollectionPage collection_page;

    [GtkChild]
    private unowned UI.ConsolePage console_page;

    public Window (Gtk.Application app) {
        Object (application: app);

        if (app.application_id.has_suffix (".Devel")) {
            add_css_class ("devel");
        }

        /* We don't want to animate the first page transition */
        navigation.set_animate_transitions (false);

        var css_provider = new Gtk.CssProvider ();
        css_provider.load_from_resource ("/org/gnome/Boxes/style.css");

	/*
	 * warning: `Gtk.StyleContext' has been deprecated since 4.10 is a vala bug.
	 * Refer https://gitlab.gnome.org/GNOME/vala/-/issues/1429.
	 */
        Gtk.StyleContext.add_provider_for_display (get_display (),
                                                   css_provider,
                                                   Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

        install_action ("window.show-console", null,
                (Gtk.WidgetActionActivateFunc) show_console);
    }

    public void show_collection_page (GLib.ListStore model) {
        if (collection_page == null) {
            collection_page = new UI.CollectionPage (Boxes.app.settings);

            collection_page.notify["selected-item"].connect (() => {
                var machine = this.collection_page.selected_item as Virt.Machine;
                connect_to_display.begin (machine);
            });

            this.navigation.push (this.collection_page);
        }

        this.collection_page.set_model (model);
        this.navigation.pop_to_page (this.collection_page);

        /* After the first page has been pushed, we can animate transitions. */
        navigation.set_animate_transitions (true);
    }

    public void show_error (string title, string description, bool fatal = false) {
        navigation.push (new UI.ErrorPage () {
            title = title,
            description = description,
            fatal = fatal,
        });
    }

    /**
     *  Calls {@link Virt.Machine.open_display} and displays its errors as {@link UI.ErrorPage}.
     */
    public async void connect_to_display (Virt.Machine machine, bool is_main_window = true) {
        machine.stopped.connect (() => {
            pop_display (is_main_window);
        });
        machine.stop_requested.connect (() => {
            pop_display (is_main_window);
        });

        try {
            yield machine.open_display ();
        } catch (Virt.MachineError error) {
            navigation.push (new UI.ErrorPage () {
                title = _("Failed to Open Display"),
                description = error.message,
            });

            return;
        }

        try {
            var display_page = new UI.DisplayPage (machine) {
                can_pop = is_main_window,
            };

            this.navigation.push (display_page);
        } catch (UI.DisplayError error) {
            navigation.push (new UI.ErrorPage () {
               title = _("Failed to Open Virtual Display"),
               description = error.message,
            });
        }
    }

    private void pop_display (bool is_main_window) {
        if (is_main_window)
            navigation.pop_to_page (collection_page);
        else
            close ();
    }

    public void show_machine_creator_dialog (GLib.File file) {
        var source_media = new Virt.SourceMedia (file);
        if (!source_media.is_supported) {
            navigation.push (new UI.ErrorPage () {
               title = _("File type not supported"),
            });
            return;
        }

        Adw.Dialog machine_creator_dialog = new UI.MachineCreatorDialog (source_media);
        machine_creator_dialog.present (Boxes.main_window);
    }

    public void open_machine_properties (Virt.Machine machine) {
        Adw.Dialog machine_properties_dialog = new UI.MachinePropertiesDialog (machine);
        machine_properties_dialog.present (Boxes.app.active_window);
    }

    private void show_console (string action_name, Variant? param) {
        navigation.push (console_page);

        console_page.child_exited.connect (() => {
           navigation.pop_to_tag ("collection-page");
        });
    }

    public void toggle_search () {
        if (navigation.visible_page != collection_page)
            return;

        collection_page.toggle_search ();
    }
}
