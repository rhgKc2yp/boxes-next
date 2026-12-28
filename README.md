# Boxes Next

An independent fork of the [refactored GNOME Boxes](https://gitlab.gnome.org/felipeborges/boxes), a virtual machine manager for the GNOME desktop. This project is not affiliated with GNOME or GNOME Boxes.

This fork has newer bundled dependencies. The application code is unchanged.

The updated dependencies include QEMU 11.0.5, libvirt 12.10.0, SPICE 0.16.0, spice-gtk 0.43, libslirp 4.9.8, VTE 0.84.3, swtpm 0.10.2 and libtpms 0.10.3, along with libnl, libtirpc, rpcsvc-proto, json-c, spice-protocol and pyparsing. The PCI and USB ID databases have also been updated.

See the [Flatpak manifest](flatpak/org.gnome.Boxes.Devel.json) for the full list.

## Builds

All builds run on [GitHub Actions](https://github.com/rhgKc2yp/boxes-next/actions). See [GitHub Releases](https://github.com/rhgKc2yp/boxes-next/releases) for x86_64 archives for FlatPark.

For the official GNOME Boxes Flatpak, see [Flathub](https://flathub.org/apps/details/org.gnome.Boxes).

## Contributing

Dependency updates and related build changes are accepted. Application bug fixes may be accepted on a case-by-case basis. See [CONTRIBUTING.md](CONTRIBUTING.md).
