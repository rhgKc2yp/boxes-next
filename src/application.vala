/* application.vala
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

using Config;
using GVir;

namespace Boxes {
    Boxes.Application? app;
    Boxes.Window? main_window;
    Virt.Broker? libvirt_broker;

    const string[] installer_media_content_types = {
        "application/x-cd-image",
    };
    const string[] disk_media_content_types = {
        "application/x-qemu-disk",
        "application/x-raw-disk-image",
    };

    string get_disk_path (string? filename = null) {
        return Path.build_filename (Environment.get_user_data_dir (), "images",
                                    filename == null ? null : filename + ".qcow2");
    }
}

public class Boxes.Application : Adw.Application {
    public GLib.Cancellable cancellable = new GLib.Cancellable ();

    public Application () {
        Object (application_id: Config.APPLICATION_ID, flags: ApplicationFlags.DEFAULT_FLAGS |
                                                              ApplicationFlags.HANDLES_COMMAND_LINE);

        Boxes.app = this;
    }

    construct {
        ActionEntry[] action_entries = {
            { "about", this.on_about_action },
            { "preferences", this.on_preferences_action },
            { "quit", this.quit }
        };
        this.add_action_entries (action_entries, this);
        this.set_accels_for_action ("app.quit", {"<primary>q"});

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
        var win = this.active_window;
        if (win == null) {
            win = new Boxes.Window (this);
        }
        win.present ();

        activate_async.begin ();
    }

    protected override void startup () {
        set_resource_base_path ("/org/gnome/Boxes/");

        base.startup ();
    }

    protected override int command_line (GLib.ApplicationCommandLine command_line) {
        string[] args = command_line.get_arguments ();
        string[] virsh_list = {
            "virsh", "list", "--all",
        };
        int exit_status;

        for (int i = 1; i < args.length; i++) {
            if (args[i] == "list") {
                try {
                    GLib.Process.spawn_sync (null, virsh_list, null, GLib.SpawnFlags.SEARCH_PATH, null, null, null, out exit_status);
                } catch (GLib.Error error) {
                    printerr ("Failed to spawn virsh: %s", error.message);

                    return -1;
                }

                return exit_status;
            }
        }

        activate ();

        return 0;
    }

    private async void activate_async () {
        libvirt_broker = new Virt.Broker ();
        Boxes.main_window = this.active_window as Boxes.Window;

        try {
            yield libvirt_broker.open_connection (cancellable);
        } catch (GLib.Error error) {
            show_error ("Failed to initialize virtualization service", error.message, true);
            return;
        }

        Boxes.main_window.show_collection_view (libvirt_broker.model);
    }

    private void show_error (string message, string description, bool fatal = false) {
        var window = this.active_window as Boxes.Window;

        window.show_error (message, description, fatal);
    }

    public override void shutdown () {
        cancellable.cancel ();

        Boxes.libvirt_broker.close_connection ();

        base.shutdown ();
    }

    private Osinfo.Db? osinfo_db;
    public Osinfo.Db? get_osinfo_db () {
        if (osinfo_db != null)
            return osinfo_db;

        var db_loader = new Osinfo.Loader ();
        try {
            db_loader.process_default_path ();
        } catch (GLib.Error error) {
            warning ("Failed to load osinfo database: %s", error.message);
            return null;
        }

        osinfo_db = db_loader.get_db ();
        return osinfo_db;
    }

    private void on_about_action () {
        var about = new Adw.AboutDialog.from_appdata ("/org/gnome/Boxes/appdata", null);

        about.developers = { "Felipe Borges" };
        about.artists = { "Jakub Steiner" };
        about.copyright = "© 2024 Red Hat, Inc";

        about.present (this.active_window);
    }

    private void on_preferences_action () {
        message ("app.preferences action activated");
    }
}
