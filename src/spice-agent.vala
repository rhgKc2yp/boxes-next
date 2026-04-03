/* spice-agent.vala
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
using GLib;

public class Virt.SpiceAgent : GLib.Object {
    private Virt.Machine machine;

    private Spice.Session session;
    private Spice.MainChannel? main_channel;

    /* vdagent constants (see spice vd_agent.h): PRIMARY follows selection; CLIPBOARD is explicit copy. */
    private const uint CLIPBOARD_SELECTION_CLIPBOARD = 0;
    private const uint32 CLIPBOARD_UTF8_TEXT = 1;

    private ulong channel_new_handler_id = 0;
    private ulong channel_event_handler_id = 0;
    private ulong main_agent_update_handler_id = 0;

    public SpiceAgent (Virt.Machine machine) {
        this.machine = machine;

        session = new Spice.Session ();
        Spice.set_session_option (session);

        channel_new_handler_id = session.channel_new.connect (on_channel_new);
        session.host = "127.0.0.1";
        session.port = machine.spice_port.to_string ();

        debug ("Got SPICE agent port '%s' for '%s'", session.port, machine.name);
    }

    public void connect_it () throws Boxes.MachineError {
        bool ret = session.connect ();
        if (!ret) {
            throw new Boxes.MachineError.START_SPICE_AGENT ("Failed to connect agent");
        }
    }

    public void disconnect_it () {
        var session_object = session as GLib.Object;
        if (channel_new_handler_id > 0) {
            session_object.disconnect (channel_new_handler_id);
            channel_new_handler_id = 0;
        }

        if (main_channel != null) {
            var main_channel_object = main_channel as GLib.Object;
            if (channel_event_handler_id > 0) {
                main_channel_object.disconnect (channel_event_handler_id);
                channel_event_handler_id = 0;
            }

            if (main_agent_update_handler_id > 0) {
                main_channel_object.disconnect (main_agent_update_handler_id);
                main_agent_update_handler_id = 0;
            }
            main_channel = null;
        }

        session.disconnect ();
    }

    private void on_channel_new (Spice.Session spice_session, Spice.Channel channel) {
        /* We only need the Spice.MainChannel */
        if (!(channel is Spice.MainChannel))
            return;

        if (main_channel != null)
            return;

        main_channel = channel as Spice.MainChannel;
        debug ("SPICE main channel created for '%s'", machine.name);

        channel_event_handler_id = main_channel.channel_event.connect ((event) => {
            switch (event) {
              case Spice.ChannelEvent.CLOSED:
                  debug ("SPICE main channel closed for '%s'", machine.name);
                  break;
              case Spice.ChannelEvent.ERROR_LINK:
              case Spice.ChannelEvent.ERROR_CONNECT:
              case Spice.ChannelEvent.ERROR_IO:
                  debug ("SPICE main channel connection failed for '%s'", machine.name);
                  break;
              case Spice.ChannelEvent.OPENED:
                  debug ("SPICE main channel connection opened for '%s'", machine.name);
                  break;
              default:
                  warning ("Unhandled SPICE main channel event for '%s'", machine.name);
                  break;
            }
        });

        main_agent_update_handler_id = main_channel.main_agent_update.connect (() => {
            if (main_channel.agent_connected)
                debug ("SPICE agent connected for '%s'", machine.name);
        });

        main_channel.main_clipboard_selection_grab.connect (on_spice_guest_clipboard_grab);
        main_channel.main_clipboard_selection.connect (on_spice_guest_clipboard_data);

        main_channel.connect ();
    }

    private bool on_spice_guest_clipboard_grab (Spice.MainChannel channel, uint selection, uint32[] offered_types) {
        if (selection != CLIPBOARD_SELECTION_CLIPBOARD)
            return false;
        if (offered_types == null || offered_types.length == 0)
            return false;
        foreach (uint32 kind in offered_types) {
            if (kind == CLIPBOARD_UTF8_TEXT) {
                channel.clipboard_selection_request (selection, CLIPBOARD_UTF8_TEXT);
                break;
            }
        }
        return false;
    }

    private void on_spice_guest_clipboard_data (Spice.MainChannel _channel, uint selection, uint kind, uint8[] utf8) {
        if (selection != CLIPBOARD_SELECTION_CLIPBOARD)
            return;
        if (kind != CLIPBOARD_UTF8_TEXT || utf8 == null || utf8.length == 0)
            return;

        var clipboard = Boxes.main_window.get_native ().get_display ().get_clipboard ();
        clipboard.set_text ((string) utf8);
    }

}
