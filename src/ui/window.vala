/* window.vala
 *
 * Copyright 2023 Red Hat, Inc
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
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

[GtkTemplate (ui = "/org/gnome/Boxes/window.ui")]
public class Boxes.Window : Adw.ApplicationWindow {
    [GtkChild]
    private unowned Adw.NavigationView navigation;
    public Boxes.Collection collection;

    [GtkChild]
    private unowned Boxes.OsSelectionPage os_selection_page;
    [GtkChild]
    private unowned Boxes.ConsolePage console_page;

    public Window (Gtk.Application app) {
        Object (application: app);

        if (app.application_id == "org.gnome.BoxesDevel") {
            add_css_class ("devel");
        }

        /* We don't want to animate the first page transition */
        navigation.set_animate_transitions (false);

        var css_provider = new Gtk.CssProvider ();
        css_provider.load_from_resource ("/org/gnome/Boxes/style.css");
        Gtk.StyleContext.add_provider_for_display (get_display (),
                                                   css_provider,
                                                   Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

        install_action ("window.open-machine-preferences", "s",
                        (Gtk.WidgetActionActivateFunc) open_machine_preferences);
        install_action ("window.show-console", null,
                (Gtk.WidgetActionActivateFunc) show_console);
    }

    public void show_collection_view (GLib.ListStore model) {
        if (collection == null) {
            collection = new Boxes.Collection ();

            collection.notify["selected-item"].connect (() => {
                var machine = this.collection.selected_item as Virt.Machine;
                connect_to_display.begin (machine);
            });

            this.navigation.push (this.collection);
        }

        this.collection.set_model (model);
        this.navigation.pop_to_page (this.collection);

        /* After the first page has been pushed, we can animate transitions. */
        navigation.set_animate_transitions (true);
    }

    public void show_error (string title, string description, bool fatal = false) {
        navigation.push (new Boxes.ErrorPage () {
            title = title,
            description = description,
            fatal = fatal,
        });
    }

    public async void connect_to_display (Virt.Machine machine, bool is_main_window = true) {
        machine.stopped.connect (() => { pop_display (is_main_window); });

        try {
            yield machine.open_display ();
        } catch (Boxes.MachineError error) {
            navigation.push (new Boxes.ErrorPage () {
                title = "Failed to open display", // FIXME: make translatable
                description = error.message,
            });
        }

        try {
            var display = new Boxes.Display (machine) {
                can_pop = is_main_window,
            };
            display.close.connect (() => { pop_display (is_main_window); });

            this.navigation.push (display);
        } catch (Boxes.DisplayError error) {
            navigation.push (new Boxes.ErrorPage () {
               title = "Failed to Open Virtual Display", // FIXME: make translatable
               description = error.message,
            });
        }
    }

    private void pop_display (bool is_main_window) {
        if (is_main_window)
            navigation.pop_to_page (collection);
        else
            close ();
    }

    public void show_assistant (GLib.File file) {
        var source_media = new Virt.SourceMedia (file);
        if (!source_media.is_supported) {
            navigation.push (new Boxes.ErrorPage () {
               title = "File type not supported", // FIXME: make translatable
            });
            return;
        }

        var assistant_page = new Boxes.Assistant (source_media);
        navigation.push (assistant_page);

        os_selection_page.os_selected.connect ((os) => {
            assistant_page.select_os (os);
            navigation.pop ();
        });
    }

    public void open_machine_preferences (Gtk.Widget widget, GLib.Variant parameter) {
        var domain_name = parameter.get_string ();
        Virt.Machine machine = Boxes.libvirt_broker.get_machine_by_name (domain_name);
        Adw.NavigationPage preferences_page = new Boxes.Preferences (machine);
        navigation.push (preferences_page);

        machine.deleted.connect (() => navigation.pop_to_page (collection));
    }

    private void show_console () {
        navigation.push (console_page);

        console_page.child_exited.connect (() => {
           navigation.pop_to_tag ("collection-page");
        });
    }
}
