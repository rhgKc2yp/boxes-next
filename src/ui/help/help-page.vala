/* help-page.vala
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

void open_help (string article_id) {
    var dialog = new UI.HelpPage (article_id);
    var help_page = dialog.child;

    dialog.open_in_new_window.connect (() => {
        var window = new Adw.Window () {
            title = dialog.title,
            default_width = dialog.content_width,
            default_height = dialog.content_height,
        };

        help_page.unparent ();
        window.set_content (help_page);

        window.present ();
        GLib.Timeout.add_once (200, () => { dialog.close (); });
    });
    dialog.present (Boxes.app.active_window);
}

[GtkTemplate (ui = "/org/gnome/Boxes/help/help-page.ui")]
public class UI.HelpPage : Adw.Dialog {
    public string text { get; set; }

    [GtkChild]
    private unowned Gtk.Button new_window_button;
    public signal void open_in_new_window ();

    public HelpPage (string article_id) {
        load_article (article_id);
    }

    private void load_article (string article_id) {
        var resource_path = @"/org/gnome/Boxes/help:$(article_id)";

        try {
            var bytes = GLib.resources_lookup_data (resource_path, GLib.ResourceLookupFlags.NONE);
            var content = (string) bytes.get_data ();

            var lines = content.split ("\n", 2);
            if (lines.length > 0) {
                var title_line = lines[0].strip ();
                this.title = title_line.substring (2);
            }

            format_text (lines[1].strip ());
        } catch (GLib.Error error) {
            warning ("Failed to load help article '%s': %s", article_id, error.message);
        }
    }

    private void format_text (string md_text) {
        var lines = md_text.split ("\n");
        var formatted_lines = new string[lines.length];

        for (int i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line.has_prefix ("## ")) {
                var heading = line.substring (3);
                formatted_lines[i] = "<big><b>%s</b></big>".printf (Markup.escape_text (heading));
            } else if (line.has_prefix ("### ")) {
                var heading = line.substring (4);
                formatted_lines[i] = "<b>%s</b>".printf (Markup.escape_text (heading));
            } else {
                formatted_lines[i] = line;
            }
        }

        this.text = string.joinv ("\n", formatted_lines);
    }

    [GtkCallback]
    private void on_new_window_button_clicked () {
        new_window_button.visible = false;

        open_in_new_window ();
    }
}
