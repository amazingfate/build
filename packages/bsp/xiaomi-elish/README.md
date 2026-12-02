# Elish UEFI images

Use `BOARD=xiaomi-elish BRANCH=edge` for the Elish image.
The board configuration installs Elish dependencies, firmware hooks and services.
The firmware hook includes firmware only.
The initramfs module list includes `msm` and the `novatek-nvt-spi` touch driver.
Initramfs-tools handles module inclusion and loading through `/etc/initramfs-tools/modules`.
The BSP keeps the original UCM, USB recovery and Bluetooth installation functions.
Both initramfs functions use inline heredocs and `add_file_from_stdin_to_bsp_destination`.
The generic `uefi-arm64-dt` image does not install the Elish BSP.
Userspace integration targets Debian trixie/forky/sid and Ubuntu resolute.
The board uses distribution packages without the former noble PPA.
Install `hexagonrpcd`, not the PPA package `hexagonrpc`.
The BSP configures `hexagonrpcd.service` for `/dev/fastrpc-sdsp` and Elish firmware.
The image build enables this service.
`unudhcpd` still comes from the Armbian repository.
Verify its availability before adding another release.

Package references: [Debian trixie](https://packages.debian.org/trixie/hexagonrpcd),
[Ubuntu resolute](https://packages.ubuntu.com/resolute/otherosfs/hexagonrpcd).
These package checks do not replace hardware validation.

Build a complete image with `./compile.sh build` and the project's image options.
The `kernel` command only builds kernel packages.

The build publishes three images in `output/images`:

| File | Destination |
| --- | --- |
| `<version>.efi.img` | Existing EFI system partition, mounted at `/boot/efi` |
| `<version>.rootfs.img` | Existing Linux root partition, mounted at `/` |
| `<version>.u-boot.img` | `fastboot boot` or selected Android `boot_a` or `boot_b` partition |

The build uses a temporary GPT image to extract the EFI and rootfs images.
Flash the individual images into the existing UFS partitions to keep the device's GPT.
Confirm partition labels, sizes and backups on the device before flashing.
This repository does not assume partition numbers or repurpose Android userdata.
The EFI image uses 4096-byte FAT sectors. The root image uses 4096-byte ext4 blocks.
GRUB locates `/boot/grub` by filesystem UUID. Exporting preserves both filesystem UUIDs.

Elish defaults to a 257 MiB FAT32 ESP with 4096-byte sectors.
The exported EFI image must fit the device's ESP. Fastboot does not resize the FAT filesystem.
Read the device's partition size with `fastboot getvar partition-size:esp` before flashing.
Set `UEFISIZE=<MiB>` in the image build to select another size that fits the partition.
For example, a 285 MiB ESP accepts the default 257 MiB image or `UEFISIZE=285`.
A 256 MiB FAT32 image has too few clusters at this sector size. Do not truncate existing FAT images.
Flashing a smaller filesystem leaves unused space at the partition's end. The device's GPT remains unchanged.

The image build also builds and installs `linux-u-boot-xiaomi-elish-edge`.
Build only the U-Boot package with:

```sh
./compile.sh uboot BOARD=xiaomi-elish BRANCH=edge
```

Sources use U-Boot v2026.10, commit `5508406582f6f7120dce0c4b3059819a41788db2`.
The patches in `patch/u-boot/u-boot-xiaomi-elish` add the EFI boot profile, detect the panel
and current ABL slot, and boot the built-in recovery.
The unified image uses the CSOT default DTB. ABL detection selects the actual panel.
Unknown panel identity falls back to CSOT. Verify both panels on hardware.

The deb appears in `output/debs`; it includes the image, configuration, build metadata and installer.
The installed image is `/usr/lib/linux-u-boot-edge-xiaomi-elish/u-boot-xiaomi-elish.img`.
The image build exports U-Boot with a recovery UKI beside the EFI and rootfs images in `output/images`.
All three exports use the same version prefix and Armbian's compression and checksum settings.
Decompress `<version>.u-boot.img` before using it.
Run `fastboot boot` to start it temporarily, or flash it to the intended boot partition:

```sh
fastboot boot "<version>.u-boot.img"
# For persistent installation:
fastboot flash boot_a "<version>.u-boot.img"
# Or select boot_b instead.
```

The unified image supports both BOE and CSOT panels.
The GPT image contains no Android boot partition. Image construction does not flash U-Boot.
Staging `ELISH_UBOOT_DIST` or a separate firmware distribution is no longer required.

On the running Elish tablet, preview and install with:

```sh
sudo elish-install-uboot --dry-run
sudo elish-install-uboot
```

The installer reads exactly one `slot_suffix=_a` or `slot_suffix=_b` from `/proc/cmdline`.
It writes only the matching UFS `boot_a` or `boot_b` partition and verifies the written bytes.
It rejects ambiguous labels, non-UFS devices, invalid slots and images larger than the partition.
It accepts an optional image path after `--dry-run`.
Back up the selected boot partition before flashing.
Deb installation does not flash firmware by default.
`FORCE_UBOOT_UPDATE=yes` runs the installer with the installed recovery payload.
Kernel upgrades do not invoke this installer.

U-Boot tries USB EFI and the EFI boot manager first in both boot modes.
If those attempts return, U-Boot starts the recovery UKI from the ABL ramdisk in RAM.
If the RAM payload is unavailable or fails, U-Boot tries the booted UFS slot.
The U-Boot menu also provides `Built-in Linux recovery`.
Stubble selects the BOE or CSOT Linux DTB using the panel identity from U-Boot.

Recovery stays in its initramfs. It never mounts rootfs or runs `switch_root` automatically.
USB NCM uses `172.16.42.1`; DHCP assigns `172.16.42.2` to the host.
Connect with `ssh root@172.16.42.1` using the image's build-time root password or authorized key.
Later rootfs password changes do not update this recovery snapshot.
Partitioning and formatting remain manual.
Recovery includes `parted`, `sfdisk`, `blkid`, `lsblk`, FAT/ext4 formatting and filesystem checks.
Use `lsblk -o NAME,SIZE,TYPE,PARTLABEL` to identify the existing UFS layout first.

The image build creates and installs an `armbian-elish-recovery` deb in `output/debs`.
This package stores the recovery UKI beside the native U-Boot image.
Run `elish-install-uboot` without an image path to combine the installed U-Boot image and recovery payload.
The installer also accepts the FIT payload from older recovery packages.
The standalone `uboot` build creates the loader only; recovery also needs the image's kernel and userspace.
Kernel upgrades leave the boot partition and recovery snapshot unchanged.
Rebuild the complete image to refresh the snapshot, then explicitly install the new firmware.
The bundled boot image has a 128 MiB build limit. The installer also checks the real partition capacity.
Validate fallback boot, USB networking and SSH on both panel variants before release.

Install a new UEFI rootfs. Migration from an existing ABL rootfs is unsupported.
The image build installs userspace dependencies before kernel packages.
Install the `uefi-arm64-dt` kernel, regenerate initramfs, then run `update-grub`.
Provide and mount an ESP before installing GRUB with `--removable --no-nvram`.
Flash the unified U-Boot image before first boot. BSP installation does not replace firmware.

GRUB reads the current slot from U-Boot SMBIOS type 128 on every boot.
It removes static `slot_suffix` arguments from the standard Linux menu configuration.
Custom menu entries must pass `$uboot_ab_cmdline` once.
The distribution's `qbootctl.service` runs `qbootctl -m`.
It reads `slot_suffix` to mark the booted slot successful.
Missing or malformed arguments follow [qbootctl's native behavior](https://github.com/linux-msm/qbootctl/blob/0.2.2/bootctrl_impl.c).

Keep kernels and initramfs files in the root filesystem's `/boot`.
Each Stubble kernel embeds matching BOE and CSOT device trees.
Rebuild the kernel package after changing either device tree.
Do not add a GRUB `devicetree` command.
Keep versioned kernel and initramfs pairs for rollback.

The display quirks apply only to Elish. The PLL quirk also requires bonded C-PHY.
The DSI0 trigger derives from Dmitry Baryshkov's synchronization change.
The PLL sequence derives from Neil Armstrong's `93c97bc8d85d` fix.
The development test-pattern patch is removed.
Verify display operation after its removal and check other devices before release.

Hardware acceptance still requires both panels, dynamic slot handoff, audio, touch, Wi-Fi, Bluetooth and charging.
Perform two kernel upgrades and one rollback with unchanged Android boot partition hashes.
Record the device's memory size, panel identity, firmware hash and running DTB for each test.
