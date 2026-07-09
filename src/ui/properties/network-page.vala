/* network-page.vala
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

[GtkTemplate (ui = "/org/gnome/Boxes/properties/network-page.ui")]
public class UI.MachineNetworkPage : UI.BasePropertiesPage {
    [GtkChild]
    private unowned Adw.ActionRow ssh_cmd_row;

    [GtkChild]
    private unowned Adw.SwitchRow ssh_row;
    private uint ssh_forward_port;
    [GtkChild]
    private unowned Adw.SwitchRow http_row;
    private uint http_forward_port;

    private string vsock_ssh_command;

    construct {
        info_button.visible = true;

        info_button.clicked.connect (() => { open_help ("vm-shares"); });
    }

    public override void setup_page () {
        setup_vsock_row ();
        setup_port_forwarding_rows ();
    }

    private void setup_port_forwarding_rows () {
        try {
            var forwards = machine.editor.get_port_forwarding ();
            foreach (var port in forwards) {
                uint host_port = port.host_port;

                if (port.vm_port == 22) {
                    ssh_forward_port = host_port;
                    ssh_row.subtitle = get_ssh_subtitle (host_port);
                    ssh_row.active = true;

                    continue;
                }
                if (port.vm_port == 80) {
                    http_forward_port = host_port;
                    http_row.subtitle = get_http_subtitle (host_port);
                    http_row.active = true;

                    continue;
                }
                // TODO: create custom port row
            }
        } catch (GLib.Error error) {
            warning ("Failed to get port forwarding configuration: %s", error.message);
        }

        var broker = Virt.Broker.get_default ();
        if (!ssh_row.active) {
            ssh_forward_port = broker.get_available_forward (22);
            ssh_row.subtitle = get_ssh_subtitle (ssh_forward_port);
        }
        if (!http_row.active) {
            http_forward_port = broker.get_available_forward (80);
            http_row.subtitle = get_http_subtitle (http_forward_port);
        }
    }

    private void update_port_forwarding (Adw.SwitchRow row, uint vm_port, uint host_port, string subtitle) {
        try {
            var forwards = machine.editor.get_port_forwarding ();
            var updated_forwards = new GenericArray<Virt.PortForward> ();

            foreach (var port in forwards) {
                if (port.vm_port != vm_port) {
                    updated_forwards.add (port);
                }
            }

            if (row.active) {
                updated_forwards.add (new Virt.PortForward () {
                    vm_port = vm_port,
                    host_port = host_port
                });
                row.subtitle = subtitle;
            }

            machine.editor.set_port_forwarding (updated_forwards.data);

            var broker = Virt.Broker.get_default ();
            broker.update_forwarded_ports ();
        } catch (GLib.Error error) {
            warning ("Failed to update port forwarding for vm_port %u: %s", vm_port, error.message);
        }
    }

    [GtkCallback]
    private void on_ssh_row_active () {
        update_port_forwarding (
            ssh_row,
            22,
            ssh_forward_port,
            get_ssh_subtitle (ssh_forward_port)
        );
    }

    [GtkCallback]
    private void on_http_row_active () {
        update_port_forwarding (
            http_row,
            80,
            http_forward_port,
            get_http_subtitle (http_forward_port)
        );
    }

    private void setup_vsock_row () {
        try {
            int cid = (int)machine.info.get_vsock_device_address ();
            ssh_cmd_row.visible = cid > 0;

            vsock_ssh_command = ssh_cmd_row.subtitle = "ssh vsock/%d".printf (cid);
        } catch (GLib.Error error) {
            ssh_cmd_row.visible = false;
        }
    }

    [GtkCallback]
    private async void launch_ssh_command_in_terminal () {
        try {
            var quoted_command = GLib.Shell.quote (vsock_ssh_command);
            var script = "exec \"${SHELL:-/bin/sh}\" -c %s".printf (quoted_command);
            var command_line = "flatpak-spawn --host xdg-terminal-exec /bin/sh -c %s".printf (GLib.Shell.quote (script));
            var app_info = GLib.AppInfo.create_from_commandline (command_line, null, GLib.AppInfoCreateFlags.NONE);
            app_info.launch (null, null);
        } catch (GLib.Error error) {
            warning ("Failed to launch terminal with SSH command: %s", error.message);
        }
    }

    [GtkCallback]
    private async void copy_ssh_login_command () {
        get_clipboard ().set_text (vsock_ssh_command);
    }

    private string get_ssh_subtitle (uint port) {
        return _(@"Access with <b>ssh localhost -p $(port)</b>");
    }

    private string get_http_subtitle (uint port) {
        return _(@"Available at <a href='http://localhost:$(port)'>http://localhost:$(port)</a>");
    }
}
