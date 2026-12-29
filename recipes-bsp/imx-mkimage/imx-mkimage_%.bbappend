FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI:append = " file://0002-Redirect-the-kernel-DTB-used-by-SRG091X.patch"
