#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Beckhoff Automation GmbH & Co. KG
#
# Load simpledrm (CONFIG_DRM_SIMPLEDRM=m) from the initramfs, so plymouth has
# a DRM device on the firmware frame buffer before the native GPU driver is
# loaded from the root file system.

check() {
	find "${srcmods:-/lib/modules/${kernel}}" -name 'simpledrm.ko*' -print -quit | grep --quiet .
}

depends() {
	return 0
}

installkernel() {
	hostonly='' instmods simpledrm
}

install() {
	mkdir --parents "${initdir}/etc/cmdline.d"
	echo "rd.driver.pre=simpledrm" > "${initdir}/etc/cmdline.d/20-bhf-simpledrm.conf"
}
