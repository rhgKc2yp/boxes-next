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
using Gdk;
using Gtk;

public class Virt.SpiceAgent : GLib.Object {
    private Virt.Machine machine;

    private Spice.Session session;
    private Spice.MainChannel? main_channel;
    private Gdk.Clipboard clipboard;

    public bool agent_connected { get; private set; default = false; }

    /* vdagent constants (see spice vd_agent.h): PRIMARY follows selection; CLIPBOARD is explicit copy. */
    private const uint CLIPBOARD_SELECTION_CLIPBOARD = 0;
    private const uint32 CLIPBOARD_UTF8_TEXT = 1;
    private const uint32 CLIPBOARD_IMAGE_PNG = 2;
    private const uint32 CLIPBOARD_IMAGE_BMP = 3;
    private const uint32 CLIPBOARD_IMAGE_TIFF = 4;
    private const uint32 CLIPBOARD_IMAGE_JPG = 5;
    /* Capability index in vd_agent.h (VD_AGENT_CAP_* enums). grab/notify/release by-demand require this. */
    private const uint32 VD_AGENT_CAP_CLIPBOARD_BY_DEMAND = 5;

    private ulong channel_new_handler_id = 0;
    private ulong channel_event_handler_id = 0;
    private ulong main_agent_update_handler_id = 0;
    private ulong host_clipboard_changed_handler_id = 0;
    private ulong clipboard_selection_grab_id = 0;
    private ulong clipboard_selection_id = 0;
    private ulong clipboard_selection_request_id = 0;

    private bool clipboard_sharing_enabled = false;

    public SpiceAgent (Virt.Machine machine) {
        this.machine = machine;

        session = new Spice.Session ();
        Spice.set_session_option (session);

        channel_new_handler_id = session.channel_new.connect (on_channel_new);
        session.host = "127.0.0.1";
        session.port = machine.info.spice_port.to_string ();

        debug ("Got SPICE agent port '%s' for '%s'", session.port, machine.name);
    }

    public void connect_it () throws Virt.MachineError {
        bool ret = session.connect ();
        if (!ret) {
            throw new Virt.MachineError.START_SPICE_AGENT ("Failed to connect agent");
        }

        unowned Gdk.Display? display = Gdk.Display.get_default ();
        if (display == null) {
            throw new Virt.MachineError.START_SPICE_AGENT ("No Gdk display available");
        }

        clipboard = display.get_clipboard ();
    }

    public void disconnect_it () {
        if (host_clipboard_changed_handler_id > 0) {
            clipboard.disconnect (host_clipboard_changed_handler_id);
            host_clipboard_changed_handler_id = 0;
        }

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
            agent_connected = main_channel.agent_connected;
            if (main_channel.agent_connected) {
                debug ("SPICE agent connected for '%s'", machine.name);
                if (machine.info.share_clipboard && !clipboard_sharing_enabled)
                    setup_host_clipboard_monitoring ();
            } else {
                debug ("SPICE agent disconnected for '%s'", machine.name);
            }
        });

        machine.info.notify["share-clipboard"].connect (() => {
            if (machine.info.share_clipboard)
                enable_clipboard_sharing ();
            else
                disable_clipboard_sharing ();
        });
        if (machine.info.share_clipboard)
            enable_clipboard_sharing ();

        main_channel.connect ();
    }

    private void setup_host_clipboard_monitoring () {
        if (main_channel.agent_test_capability (VD_AGENT_CAP_CLIPBOARD_BY_DEMAND)) {
            host_clipboard_changed_handler_id = clipboard.changed.connect (on_host_clipboard_changed);
            forward_host_clipboard_to_guest.begin ();
            clipboard_sharing_enabled = true;
        }
    }

    private void enable_clipboard_sharing () {
        if (!clipboard_sharing_enabled)
            setup_host_clipboard_monitoring ();

        clipboard_selection_grab_id =
            main_channel.main_clipboard_selection_grab.connect (request_guest_clipboard_data);
        clipboard_selection_id =
            main_channel.main_clipboard_selection.connect (set_host_clipboard_data);
        clipboard_selection_request_id =
            main_channel.main_clipboard_selection_request.connect (on_guest_clipboard_request);
    }

    private void disable_clipboard_sharing () {
        if (host_clipboard_changed_handler_id > 0) {
            clipboard.disconnect (host_clipboard_changed_handler_id);
            host_clipboard_changed_handler_id = 0;
        }

        var main_channel_object = main_channel as GLib.Object;
        if (clipboard_selection_grab_id > 0) {
            main_channel_object.disconnect (clipboard_selection_grab_id);
            clipboard_selection_grab_id = 0;
        }

        if (clipboard_selection_id > 0) {
            main_channel_object.disconnect (clipboard_selection_id);
            clipboard_selection_id = 0;
        }

        if (clipboard_selection_request_id > 0) {
            main_channel_object.disconnect (clipboard_selection_request_id);
            clipboard_selection_request_id = 0;
        }

        main_channel.clipboard_selection_release (CLIPBOARD_SELECTION_CLIPBOARD);

        clipboard_sharing_enabled = false;
    }

    private bool request_guest_clipboard_data (Spice.MainChannel channel, uint selection, uint32[] offered_types) {
        if (selection != CLIPBOARD_SELECTION_CLIPBOARD)
            return false;
        if (offered_types == null || offered_types.length == 0)
            return false;

        /* Prefer images over text when both are available */
        foreach (uint32 kind in offered_types) {
            if (kind == CLIPBOARD_IMAGE_PNG) {
                channel.clipboard_selection_request (selection, CLIPBOARD_IMAGE_PNG);
                return false;
            }
        }
        foreach (uint32 kind in offered_types) {
            if (kind == CLIPBOARD_IMAGE_BMP || kind == CLIPBOARD_IMAGE_TIFF || kind == CLIPBOARD_IMAGE_JPG) {
                channel.clipboard_selection_request (selection, kind);
                return false;
            }
        }
        foreach (uint32 kind in offered_types) {
            if (kind == CLIPBOARD_UTF8_TEXT) {
                channel.clipboard_selection_request (selection, CLIPBOARD_UTF8_TEXT);
                return false;
            }
        }
        return false;
    }

    private void set_host_clipboard_data (Spice.MainChannel _channel, uint selection, uint kind, uint8[] data) {
        if (selection != CLIPBOARD_SELECTION_CLIPBOARD)
            return;
        if (data == null || data.length == 0)
            return;

        GLib.SignalHandler.block_by_func (clipboard, (void*) on_host_clipboard_changed, this);

        if (kind == CLIPBOARD_UTF8_TEXT) {
            clipboard.set_text ((string) data);
        } else if (kind == CLIPBOARD_IMAGE_PNG || kind == CLIPBOARD_IMAGE_BMP ||
                   kind == CLIPBOARD_IMAGE_TIFF || kind == CLIPBOARD_IMAGE_JPG) {
            try {
                var bytes = new GLib.Bytes (data);
                var texture = Gdk.Texture.from_bytes (bytes);
                clipboard.set_texture (texture);
            } catch (Error e) {
                warning ("Failed to set clipboard image: %s", e.message);
            }
        }

        GLib.SignalHandler.unblock_by_func (clipboard, (void*) on_host_clipboard_changed, this);
    }

    private void on_host_clipboard_changed () {
        forward_host_clipboard_to_guest.begin ();
    }

    private async void forward_host_clipboard_to_guest () {
        var formats = clipboard.get_formats ();

        /* Check for image first, then fall back to text */
        if (formats.contain_gtype (typeof (Gdk.Texture))) {
            try {
                var texture = yield clipboard.read_texture_async (null);
                if (texture != null) {
                    var bytes = texture.save_to_png_bytes ();
                    uint32[] types = { CLIPBOARD_IMAGE_PNG };
                    main_channel.clipboard_selection_grab (CLIPBOARD_SELECTION_CLIPBOARD, types);
                    main_channel.clipboard_selection_notify (CLIPBOARD_SELECTION_CLIPBOARD, CLIPBOARD_IMAGE_PNG,
                                                             bytes.get_data ());
                    return;
                }
            } catch (Error e) {
                debug ("Failed to read clipboard image: %s", e.message);
            }
        }

        /* Try text */
        try {
            string? text = yield clipboard.read_text_async (null);
            if (text != null && text.length > 0) {
                uint32[] types = { CLIPBOARD_UTF8_TEXT };
                main_channel.clipboard_selection_grab (CLIPBOARD_SELECTION_CLIPBOARD, types);
                main_channel.clipboard_selection_notify (CLIPBOARD_SELECTION_CLIPBOARD, CLIPBOARD_UTF8_TEXT,
                                                         utf8_bytes_from_string (text));
                return;
            }
        } catch (Error e) {
            debug ("Failed to read clipboard text: %s", e.message);
        }

        /* Nothing available */
        main_channel.clipboard_selection_release (CLIPBOARD_SELECTION_CLIPBOARD);
    }

    private bool on_guest_clipboard_request (uint selection, uint request_type) {
        if (selection != CLIPBOARD_SELECTION_CLIPBOARD)
            return false;
        if (!main_channel.agent_test_capability (VD_AGENT_CAP_CLIPBOARD_BY_DEMAND))
            return false;

        if (request_type == CLIPBOARD_UTF8_TEXT) {
            forward_host_clipboard_text_to_guest.begin (selection);
            return true;
        } else if (request_type == CLIPBOARD_IMAGE_PNG || request_type == CLIPBOARD_IMAGE_BMP ||
                   request_type == CLIPBOARD_IMAGE_TIFF || request_type == CLIPBOARD_IMAGE_JPG) {
            forward_host_clipboard_image_to_guest.begin (selection, request_type);
            return true;
        }

        return false;
    }

    private async void forward_host_clipboard_text_to_guest (uint selection) {
        try {
            string? text = yield clipboard.read_text_async (null);
            if (text == null || text.length == 0) {
                main_channel.clipboard_selection_release (selection);
                return;
            }
            main_channel.clipboard_selection_notify (selection, CLIPBOARD_UTF8_TEXT,
                                                     utf8_bytes_from_string (text));
        } catch (Error e) {
            main_channel.clipboard_selection_release (selection);
        }
    }

    private async void forward_host_clipboard_image_to_guest (uint selection, uint32 request_type) {
        try {
            var texture = yield clipboard.read_texture_async (null);
            if (texture == null) {
                main_channel.clipboard_selection_release (selection);
                return;
            }

            GLib.Bytes bytes;
            if (request_type == CLIPBOARD_IMAGE_PNG) {
                bytes = texture.save_to_png_bytes ();
            } else {
                /* For other formats, convert to PNG as fallback */
                bytes = texture.save_to_png_bytes ();
            }

            main_channel.clipboard_selection_notify (selection, request_type, bytes.get_data ());
        } catch (Error e) {
            main_channel.clipboard_selection_release (selection);
        }
    }

    public void transfer_files (GLib.List<string> uris) {
        if (main_channel == null) {
            warning ("Main channel not available for file transfer");
            return;
        }

        if (!main_channel.agent_connected) {
            warning ("SPICE agent not connected");
            return;
        }

        GLib.File[] files = {};
        foreach (string uri in uris) {
            var file = GLib.File.new_for_uri (uri);
            files += file;
        }
        files += null;

        main_channel.file_copy_async.begin (files, GLib.FileCopyFlags.NONE, null, null, (obj, res) => {
            try {
                main_channel.file_copy_async.end (res);
                debug ("File transfer completed successfully");
            } catch (GLib.Error error) {
                warning ("File transfer failed: %s", error.message);
            }
        });
    }

    private static uint8[] utf8_bytes_from_string (string text) {
        char[] raw = text.to_utf8 ();

        /* Trim trailing \0 */
        int n = raw.length;
        if (n > 0 && raw[n - 1] == 0)
            n--;

        return (uint8[]) raw[0:n];
    }
}
