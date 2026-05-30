# Virtual Machine Storage

Virtual machines use disk images to store their operating system, applications, and data. Boxes creates and manages these disk images automatically.

Each virtual machine has at least one disk image file that acts as its primary storage. This file grows dynamically as you install software and save data within the virtual machine.

## Storage Tips

* "Export" makes a copy of your virtual machine storage file
* You can create new virtual machines from storage files
* You can use this to share virtual machines with other Boxes users
* This can also be useful as a way of backup (consider also using snapshots)
• The "Disk Size" shown in the virtual machine "Properties" is the maximum capacity, not the current file size (see "Used Space" for the actual size of your virtual machine storage file)
• Disk images grow as needed but won't shrink automatically

## Managing Storage

To free up space on your host system, you can delete virtual machines you no longer need. Each VM's disk image will be removed along with the machine.

## Disk Resizing Known Issues

Some operating systems require manual intervention to adapt to changes of virtual disk size.

### Known to Work
 * Fedora/RHEL/CentOS don't have issues with resizing disk sizes

### Known Issues

* GNOME OS breaks when resizing a disk image


