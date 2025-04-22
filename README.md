# GNOME Boxes

A virtual machine management application for the GNOME desktop.

Boxes creates, configures, and runs local virtual machines with minimal setup.

Internally, Boxes bundles [QEMU](https://qemu.org) and the [Libvirt daemon](https://libvirt.org/daemons.html#id2) within its [Flatpak](https://docs.flatpak.org/) container, running virtual machines under the [qemu:///session session mode](https://libvirt.org/daemons.html#operating-modes). This self-contained approach requires no external virtualization services or system-wide dependencies.

Boxes uses [libmks](https://gitlab.gnome.org/GNOME/libmks/) for its virtual machine virtual display widget and [libosinfo](https://libosinfo.org) to auto-configure VMs with optimal defaults for each supported operating system.

# Installing

Boxes is exclusively distributed as a Flatpak and is only officially available on Flathub.

[![Download on Flathub](https://flathub.org/api/badge?svg&locale=en)](https://flathub.org/apps/details/org.gnome.Boxes)

# User Support

For usage assistance, general questions, or feature requests, visit [GNOME Discourse](https://discourse.gnome.org/tags/boxes) and create a topic under the `Applications` category using the `boxes` tag.

# Contributing

Read our [CONTRIBUTING.md](CONTRIBUTING.md) guide to get started.