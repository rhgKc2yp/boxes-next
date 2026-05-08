/* troubleshoot-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/troubleshoot-page.ui")]
public class UI.MachineTroubleshootPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned Gtk.Stack stack;
    [GtkChild]
    private unowned Adw.PreferencesGroup log_group;
    [GtkChild]
    private unowned Gtk.ActionBar action_bar;

    private string machine_title = "";

    public void set_machine (Virt.Machine machine) {
        this.machine = machine;

        machine_title = machine.info.get_machine_title ();
        /* Translators: %s is the title of the virtual machine. e.g. "GNOME OS" */
        title = _("%s Logs").printf (machine_title);

        shown.connect (page_shown);
        log_group.bind_model (machine.logs, create_log_row);
    }

    private async void page_shown () {
        try {
            yield machine.fetch_logs ();
            stack.visible_child_name = "logs-page";
            action_bar.revealed = true;
        } catch (GLib.Error error) {
            toast_overlay.add_toast (new Adw.Toast (error.message));
        }
    }

    private Gtk.Widget create_log_row (GLib.Object item) {
        var log = item as Gtk.StringObject;

        return new Adw.ActionRow () {
            title = log.string,
        };
    }

    private string? get_log_text () {
        var text = new GLib.StringBuilder ();

        GLib.ListStore logs = machine.logs;
        for (uint i = 0; i < logs.get_n_items (); i++) {
            var log = logs.get_item (i) as Gtk.StringObject;

            text.prepend (log.string + "\n");
        }

        return text.str;
    }


    [GtkCallback]
    private async void copy_logs_to_clipboard () {
        get_clipboard ().set_text (get_log_text ());

        toast_overlay.add_toast (new Adw.Toast (_("Logs copied to clipboard")));
    }

    private const string REPORT_EMAIL = "issues@gnomeboxes.org";
    [GtkCallback]
    private async void report_issue () {
        string text = get_log_text ();

        get_clipboard ().set_text (text);
        /* Translators: email body when the user is reporting a Boxes issue */
        string body = GLib.Uri.escape_string (
            _("The full log was copied to your clipboard, please paste it below.\n\nBriefly describe your issue in the email subject. Feel free to add more information in the message body."), null, true);
        string uri = "mailto:%s?body=%s".printf (REPORT_EMAIL, body);

        var win = get_root () as Gtk.Window;
        var launcher = new Gtk.UriLauncher (uri);
        try {
            yield launcher.launch (win, null);
        } catch (Error e) {
            warning ("Failed to open email client: %s", e.message);
            toast_overlay.add_toast (new Adw.Toast (_("Could not open email client — log copied to clipboard")));
        }
    }
}
