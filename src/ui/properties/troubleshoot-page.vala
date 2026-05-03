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
public class UI.MachineTroubleshootPage : Adw.NavigationPage {
    [GtkChild]
    private unowned Adw.ToastOverlay toast_overlay;
    [GtkChild]
    private unowned GtkSource.View log_view;
    [GtkChild]
    private unowned GtkSource.Buffer log_buffer;

    private string machine_title = "";

    construct {
        GtkSource.init ();
        log_buffer.style_scheme = GtkSource.StyleSchemeManager.get_default().get_scheme ("oblivion");
    }

    public void set_machine (Virt.Machine machine) {
        machine_title = machine.info.get_machine_title ();
        /* Translators: %s is the title of the virtual machine. e.g. "GNOME OS" */
        title = _("%s Logs").printf (machine_title);

        string path = Path.build_filename (Environment.get_user_cache_dir (),
                                             "libvirt", "qemu", "log",
                                             machine.name + ".log");
        try {
            uint8[] raw;
            GLib.File file = GLib.File.new_for_path (path);
            file.load_contents (null, out raw, null);
            log_view.buffer.set_text ((string) raw, -1);
        } catch (Error e) {
            log_view.buffer.set_text (_("Could not read log file: %s").printf (e.message), -1);
        }
    }

    private string get_log_text_from_text_view () {
        Gtk.TextIter start, end;

        log_view.buffer.get_start_iter (out start);
        log_view.buffer.get_end_iter (out end);

        return log_view.buffer.get_text (start, end, false);
    }

    [GtkCallback]
    private async void copy_logs_to_clipboard () {
        log_view.get_clipboard ().set_text (get_log_text_from_text_view ());

        toast_overlay.add_toast (new Adw.Toast (_("Logs copied to clipboard")));
    }

    private const string REPORT_EMAIL = "issues@gnomeboxes.org";
    [GtkCallback]
    private async void report_issue () {
        string text = get_log_text_from_text_view ();

        log_view.get_clipboard ().set_text (text);
        /* Translators: email body when the user is reporting a Boxes issue */
        string body = GLib.Uri.escape_string (
            _("The full log was copied to your clipboard, please paste it below.\n\nBriefly describe your issue in the email subject. Feel free to add more information in the message body."), null, true);
        string uri = "mailto:%s?body=%s".printf (REPORT_EMAIL, body);

        var win = log_view.get_root () as Gtk.Window;
        var launcher = new Gtk.UriLauncher (uri);
        try {
            yield launcher.launch (win, null);
        } catch (Error e) {
            warning ("Failed to open email client: %s", e.message);
            toast_overlay.add_toast (new Adw.Toast (_("Could not open email client — log copied to clipboard")));
        }
    }
}
