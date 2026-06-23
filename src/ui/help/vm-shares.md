# Sharing Content With Your Virtual Machine

There are various ways you can share content between your system and your virtual machine. It depends on the capabilities of the operating system that you have installed in the virtual machine.

## Clipboard Sharing

Boxes shares the clipboard between your system and your virtual machine automatically. Your virtual machine needs the *spice-agent* program for this to work. The most popular Linux distributions already come with this feature pre-installed, so you don't need to do anything.

## Secure Shell (SSH) Into Your Virtual Machine

Virtual machines running Linux-based operating systems (with systemd), support systemd-ssh-proxy, which allows *ssh* connections with your virtual machines.

### Known Issues

You need to have an SSH server running inside the virtual machine. In GNOME-based operating systems, you can go to Settings -> System -> Secure Shell (SSH) to enable it.

Some users report issues with SELinux and Firewall. Therefore, try configuring those in case you can't establish an SSH connection with your virtual machine.

## Virtual CDROM File

You can select a bootable image file (.iso, .img, etc...) as a virtual CDROM device for your virtual machine. This will make the file available inside your virtual machine operating system as if it was a physical CDROM.

This can be useful for recovering a broken operating system installation. One can boot a live operating system image and use it to recover an installed system.

See also *Properties* -> *Configuration* -> *Startup Device*, where you can configure your virtual machine to start from its installed virtual disk or from the virtual CDROM file you configured in **Shares**.
