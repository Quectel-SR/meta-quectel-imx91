FILESEXTRAPATHS:prepend := "${THISDIR}/imx-mkimage:"

SRC_URI:append:mx91-nxp-bsp = " file://0002-Redirect-the-kernel-DTB-used-by-SRG091X.patch"
