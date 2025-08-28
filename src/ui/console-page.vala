/* console-page.vala
 *
 * Copyright 2025 Red Hat, Inc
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
 * Spawns [[https://www.libvirt.org/manpages/virsh.html|virsh]] in a {@link Vte.Terminal}
 *
 * This console makes it easier to debug and perform unsupported operations in
 * the virtual machines.
 *
 * It is particularly useful because the Boxes Flatpak
 * container bundles its libvirt daemon, making //virsh// hard to access from
 * outside the container.
 *
 */
[GtkTemplate (ui = "/org/gnome/Boxes/console-page.ui")]
public class Boxes.ConsolePage : Adw.NavigationPage {
    [GtkChild]
    private unowned Vte.Terminal terminal;

    private bool opened = false;

    /**
     * Emitted when the terminal detects that //virsh// has exited.
     */
    public signal void child_exited ();

    private void spawn_virsh () {
        terminal.spawn_async (Vte.PtyFlags.DEFAULT, null, { "virsh" },
                             null, GLib.SpawnFlags.SEARCH_PATH_FROM_ENVP, null, -1, null, null);
        opened = true;
    }

    [GtkCallback]
    private void on_console_page_showing_cb () {
        if (!opened) {
            spawn_virsh ();
        }
    }

    [GtkCallback]
    private void on_child_exited_cb () {
        if (!visible)
            return;

        opened = false;
        terminal.reset (true, true);

        child_exited ();
    }
}
