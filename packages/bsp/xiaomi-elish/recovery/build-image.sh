# SPDX-License-Identifier: GPL-2.0
# Sourced by the board's final-image hook after kernel installation.
function elish_build_recovery_image() {
	local recovery_src="${SRC}/packages/bsp/xiaomi-elish/recovery"
	local recovery_version recovery_module_dir
	local -a recovery_modules=()
	for recovery_module_dir in "${MOUNT}/lib/modules/${IMAGE_INSTALLED_KERNEL_VERSION}" \
		"${MOUNT}/lib/modules/${IMAGE_INSTALLED_KERNEL_VERSION}"-*; do
		[[ -d "${recovery_module_dir}" ]] && recovery_modules+=("${recovery_module_dir}")
	done
	if [[ ${#recovery_modules[@]} != 1 ]]; then
		exit_with_error "Recovery requires one installed kernel" "${IMAGE_INSTALLED_KERNEL_VERSION}"
	fi
	recovery_version="${recovery_modules[0]##*/}"
	local recovery_work recovery_chroot recovery_package recovery_deb recovery_hash recovery_stamp panel
	local recovery_lib="/usr/lib/linux-u-boot-${BRANCH}-${BOARD}"
	deploy_qemu_binary_to_chroot "${MOUNT}" "elish-recovery"
	mount_chroot "${MOUNT}/"
	recovery_work=$(mktemp -d "${MOUNT}/tmp/elish-recovery.XXXXXX")
	recovery_chroot="${recovery_work#"${MOUNT}"}"
	install -m755 "${recovery_src}/build-initramfs.sh" "${recovery_src}/init" "${recovery_work}/"
	chroot_custom "${MOUNT}" /bin/bash "${recovery_chroot}/build-initramfs.sh" \
		"${recovery_version}" "${recovery_chroot}/initrd.gz"
	run_host_command_logged python3 "${recovery_src}/extract-kernel.py" \
		"${MOUNT}/boot/vmlinuz-${recovery_version}" "${recovery_work}/Image"
	run_host_command_logged gzip -n -c "${recovery_work}/Image" ">" "${recovery_work}/kernel.gz"
	for panel in boe csot; do
		install -m644 "${MOUNT}/usr/lib/linux-image-${recovery_version}/qcom/sm8250-xiaomi-elish-${panel}.dtb" \
			"${recovery_work}/fdt-${panel}.dtb"
	done
	cat > "${recovery_work}/recovery.its" <<- 'EOF'
		/dts-v1/;
		/ {
			description = "Xiaomi Elish standalone recovery";
			#address-cells = <1>;
			images {
				kernel {
					data = /incbin/("kernel.gz");
					type = "kernel"; arch = "arm64"; os = "linux"; compression = "gzip";
					hash { algo = "sha256"; };
				};
				ramdisk {
					data = /incbin/("initrd.gz");
					type = "ramdisk"; arch = "arm64"; os = "linux"; compression = "none";
					hash { algo = "sha256"; };
				};
				fdt-boe {
					data = /incbin/("fdt-boe.dtb");
					type = "flat_dt"; arch = "arm64"; compression = "none";
					hash { algo = "sha256"; };
				};
				fdt-csot {
					data = /incbin/("fdt-csot.dtb");
					type = "flat_dt"; arch = "arm64"; compression = "none";
					hash { algo = "sha256"; };
				};
			};
		};
	EOF
	run_host_command_logged mkimage -f "${recovery_work}/recovery.its" "${recovery_work}/recovery.itb"
	run_host_command_logged python3 "${recovery_src}/bundle-uboot.py" \
		"${MOUNT}${recovery_lib}/u-boot-xiaomi-elish.img" "${recovery_work}/recovery.itb" \
		"${DESTIMG}/${version}.u-boot.img"

	# Keep the recovery snapshot across native U-Boot package upgrades.
	recovery_hash=$(sha256sum "${recovery_work}/recovery.itb" | cut -c1-12)
	recovery_stamp=$(date -u +%Y%m%d%H%M%S)
	recovery_package="${recovery_work}/package"
	mkdir -p "${recovery_package}/DEBIAN" "${recovery_package}${recovery_lib}"
	install -m644 "${recovery_work}/recovery.itb" "${recovery_package}${recovery_lib}/recovery.itb"
	cat > "${recovery_package}/DEBIAN/control" <<- EOF
		Package: armbian-elish-recovery
		Version: ${REVISION}+${recovery_version}.${recovery_stamp}.${recovery_hash}
		Architecture: arm64
		Maintainer: Armbian Developers <info@armbian.com>
		Depends: linux-u-boot-xiaomi-elish-edge, python3
		Description: Standalone Xiaomi Elish USB recovery snapshot
	EOF
	recovery_deb="armbian-elish-recovery_${REVISION}+${recovery_version}.${recovery_stamp}.${recovery_hash}_arm64.deb"
	run_host_command_logged dpkg-deb -Zxz --build --root-owner-group "${recovery_package}" "${DEB_STORAGE}/${recovery_deb}"
	install -m644 "${DEB_STORAGE}/${recovery_deb}" "${recovery_work}/recovery.deb"
	chroot_custom "${MOUNT}" dpkg -i "${recovery_chroot}/recovery.deb"
	rm -rf "${recovery_work}"
	umount_chroot "${MOUNT}/"
	undeploy_qemu_binary_from_chroot "${MOUNT}" "elish-recovery"
}
