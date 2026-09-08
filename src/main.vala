/* main.vala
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

int main (string[] args) {
    Intl.bindtextdomain (Config.GETTEXT_PACKAGE, Config.LOCALEDIR);
    Intl.bind_textdomain_codeset (Config.GETTEXT_PACKAGE, "UTF=8");
    Intl.textdomain (Config.GETTEXT_PACKAGE);

    /* libmks builds on libdex, which caches its GTypes at init time. Both must
       be initialized before any Mks API is used. */
    Dex.init ();
    Mks.init ();

    typeof (UI.BasePropertiesPage).ensure ();
    typeof (UI.GlobalMenu).ensure ();
    typeof (UI.MachineActionsMenu).ensure ();
    typeof (UI.MachineConfigurationPage).ensure ();
    typeof (UI.MachineStoragePage).ensure ();
    typeof (UI.MachineTroubleshootPage).ensure ();
    typeof (UI.OsSelectionPage).ensure ();

    var app = new Boxes.Application ();
    return app.run (args);
}
