/* error-page.vala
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
 * Reusable page for showing error messages to the user.
 */
[GtkTemplate (ui = "/org/gnome/Boxes/error-page.ui")]
public class UI.ErrorPage : Adw.NavigationPage {
    [GtkChild]
    private unowned Adw.StatusPage status_page;
    [GtkChild]
    private unowned Adw.HeaderBar headerbar;

    public new string title {
        set {
            status_page.title = value;
        }
    }

    public string description {
        set {
            status_page.description = value;
        }
    }

    public bool fatal { get; set; default = false; }

    construct {
        bind_property ("fatal", headerbar, "show-back-button", GLib.BindingFlags.INVERT_BOOLEAN);
    }
}
