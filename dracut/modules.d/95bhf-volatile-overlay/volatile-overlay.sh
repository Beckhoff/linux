#!/bin/bash

if ! getargbool 0 bhf.volatile; then
	info "[bhf-volatile-overlay]: skipping volatile rootfs"
	return 0
fi

# systemd-networkd keeps the initrd's IP configuration (KeepConfiguration=yes)
# only if / is a network filesystem [1]. With the volatile overlay, / is an
# overlayfs, so networkd would drop the IPs our NFS root depends on.
#
# networkd also treats / as a network filesystem if it has the _netdev mount
# option [2]. _netdev is a userspace-only option that libmount keeps in
# /run/mount/utab and matches to a mount by source, target and root. 
#
# We add the entry for where the overlay ends up after switch-root, since
# switch-root moves /sysroot to / without updating utab. /run survives
# switch-root, so networkd sees _netdev on / when it starts.
#
# [1] https://salsa.debian.org/systemd-team/systemd/-/blob/f02a1990fdc9417061c1f690fa0fb6179bcaa7f4/src/network/networkd-manager.c#L516-L527
# [2] https://salsa.debian.org/systemd-team/systemd/-/blob/f02a1990fdc9417061c1f690fa0fb6179bcaa7f4/src/shared/mount-util.c#L1872-L1898
if findmnt --types=nfs,nfs4 --mountpoint=/sysroot > /dev/null; then
	mkdir --parents /run/mount
	printf 'SRC=overlay TARGET=/ ROOT=/ OPTS=_netdev\n' >> /run/mount/utab
fi

# systemd-remount-fs applies the mount options from /etc/fstab to / and the
# API filesystems. With the volatile overlay, / is an overlayfs that doesn't
# match the fstab entry of the real root, so remounting it fails. Mask the
# unit at runtime, the same way `systemctl --runtime mask` would. /run
# survives switch-root, so the mask applies to the real system.
info "[bhf-volatile-overlay]: masking systemd-remount-fs.service"
mkdir --parents /run/systemd/system
ln --force --symbolic /dev/null /run/systemd/system/systemd-remount-fs.service

# systemd-pcrlock-make-policy.service stores its policy in a TPM NV index
# and keeps track of it in /var/lib/systemd/pcrlock.json. With the volatile
# overlay that file is lost on every reboot, so a new NV index is allocated
# on every boot until the TPM's NV storage is full. Skip all
# systemd-pcrlock-*.service units via a prefix drop-in [1], so we don't
# have to maintain a list of them.  Prefix drop-ins can't mask units, so we use
# a condition that is always false instead.
#
# [1] https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html
# [2] https://github.com/systemd/systemd/commit/476cfe626dac41bb9879116c701333caa2ccec24
info "[bhf-volatile-overlay]: skipping systemd-pcrlock-*.service"
mkdir --parents /run/systemd/system/systemd-pcrlock-.service.d
cat > /run/systemd/system/systemd-pcrlock-.service.d/50-bhf-volatile.conf <<- EOF
	[Unit]
	ConditionPathExists=!/run
EOF

info "[bhf-volatile-overlay]: setting up volatile rootfs"
/usr/lib/systemd/systemd-volatile-root overlay /sysroot
