/* application.vala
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

using Config;
using GVir;

namespace Boxes {
    Boxes.Application? app;
    UI.Window? main_window;
}

public class Boxes.Application : Adw.Application {
    public GLib.Cancellable cancellable = new GLib.Cancellable ();
    public GLib.Settings? settings;

    public Application () {
        Object (application_id: Config.APPLICATION_ID, flags: ApplicationFlags.DEFAULT_FLAGS);

        Boxes.app = this;

        /* FIXME: once we release, we can drop these safeguards. The schema is guaranteed to exist
         * for installed flatpaks. We just have these checks now because we are at an early development
         * phase, and some developers will be running Boxes from the build dir (rather than really installed).
         */
        var source = GLib.SettingsSchemaSource.get_default ();
        if (source != null && source.lookup ("org.gnome.Boxes", false) != null) {
            settings = new GLib.Settings ("org.gnome.Boxes");
        } else {
            warning ("GSettings schema not found, using default values");
            settings = null;
        }
    }

    construct {
        ActionEntry[] action_entries = {
            { "about", this.on_about_action },
            { "preferences", this.on_preferences_action },
            { "quit", this.on_quit_action },
            { "search", this.on_search_action }
        };
        this.add_action_entries (action_entries, this);
        this.set_accels_for_action ("app.quit", {"<primary>q"});
        this.set_accels_for_action ("app.search", {"<primary>f"});

        /* The "Show in Files" action is used for screenshot notifications. It
         * allows opening the screenshot file in the default file manager. */
        var show_in_files = new GLib.SimpleAction ("show-in-files", GLib.VariantType.STRING);
        show_in_files.activate.connect ((param) => {
            var file = GLib.File.new_for_uri (param.get_string ());
            var launcher = new Gtk.FileLauncher (file);
            launcher.open_containing_folder.begin (this.active_window, null);
        });
        this.add_action (show_in_files);
    }

    public override void activate () {
        base.activate ();

        var display = Gdk.Display.get_default ();
        if (display != null)
            Gtk.IconTheme.get_for_display (display).add_resource_path ("/org/gnome/Boxes/icons");

        var win = this.active_window;
        if (win == null) {
            win = new UI.Window (this);

            win.close_request.connect (window_close_request);
        }
        win.present ();

        activate_async.begin ();
    }

    protected override void startup () {
        set_resource_base_path ("/org/gnome/Boxes/");

        base.startup ();
    }

    private async void activate_async () {
        var broker = Virt.Broker.get_default ();
        Boxes.main_window = this.active_window as UI.Window;

        try {
            yield broker.open_connection (cancellable);
        } catch (GLib.Error error) {
            show_error ("Failed to initialize virtualization service", error.message, true);
            return;
        }

        Boxes.main_window.show_collection_page (broker.model);
    }

    private void show_error (string message, string description, bool fatal = false) {
        var window = this.active_window as UI.Window;

        window.show_error (message, description, fatal);
    }

    private void on_quit_action () {
        if (!check_running_vms ())
            quit ();
    }

    private bool ready_for_shutdown = false;
    private bool window_close_request () {
        return check_running_vms ();
    }

    private bool check_running_vms () {
        var broker = Virt.Broker.get_default ();

        if (get_windows ().length () > 1)
            return false;

        GLib.List<Virt.Machine> running_vms = broker.get_running_vms ();
        uint n_running_vms = running_vms.length ();
        if (ready_for_shutdown || n_running_vms == 0)
            return false;

        var dialog = new Adw.AlertDialog (null, null);
        if (n_running_vms == 1) {
            var machine = running_vms.first ().data as Virt.Machine;

            dialog.set_heading (_("'%s' is still running").printf (machine.info.title));
            dialog.set_body (_("You have a virtual machine still running. Do you want to stop it?"));
        } else {
            dialog.set_heading (_("Stop Virtual Machines?"));
            dialog.set_body (_("You have %d virtual machines running. Do you want to stop them all?").printf ((int)n_running_vms));
        }
        dialog.add_responses ("cancel", _("Cancel"), "force-shutdown", _("Stop All and Close"));
        dialog.set_response_appearance ("force-shutdown", Adw.ResponseAppearance.DESTRUCTIVE);

        dialog.response.connect ((response) => {
            if (response != "force-shutdown")
                return;

            running_vms.foreach ((machine) => {
                ready_for_shutdown = false;

                machine.stopped.connect (() => {
                    ready_for_shutdown = true;
                    active_window.close ();
                });

                try {
                    machine.force_shutdown ();
                } catch (GLib.Error error) {
                    warning ("Failed to shutdown VM. Trying again...");

                    try {
                        machine.force_shutdown ();
                    } catch (GLib.Error error) {
                        warning ("Failed to shutdown '%s', the Boxes Flatpak process might linger around after the window closes", machine.info.title);
                    }
                }
            });
        });

        dialog.present (active_window);
        return !ready_for_shutdown;
    }


    public bool can_close = true;
    public override void shutdown () {
        cancellable.cancel ();

        var broker = Virt.Broker.get_default ();

        /* The connection is closed when the last active window is closed.
         * Let's wait until VMs are shut down so that the broker can be disconnected safely.
         * Otherwise, the virtqemud daemon is left running in the background when the app window closes. */
        broker.connection_closed.connect (() => {
            debug ("Libvirt daemon will shutdown in 5 seconds");

            base.shutdown ();
        });
        broker.close_connection ();
    }

    private void on_about_action () {
        var about = new Adw.AboutDialog.from_appdata ("/org/gnome/Boxes/appdata", null);

        about.developers = { "Felipe Borges" };
        about.artists = { "Jakub Steiner" };
        about.copyright = "© 2024 Red Hat, Inc";

        about.add_credit_section (_("Created by"), {
            "Alexander Larsson",
            "Christophe Fergeau",
            "Felipe Borges",
            "Marc-André Lureau",
            "Zeeshan Ali (Khattak)",
        });

        about.present (this.active_window);
    }

    private void on_search_action () {
        main_window.toggle_search ();
    }

    private void on_preferences_action () {
        message ("app.preferences action activated");
    }
}
