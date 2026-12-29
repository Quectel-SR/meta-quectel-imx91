FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
        file://0001-Quectel-Add-iMX91_Quectel_SRG091X-Basic-Board-Support.patch \
		file://0002-SRG091X-Modify-the-DDR-Capacity-To-1GB.patch \
		file://0003-Use-PMIC-PF9453.patch \
		file://0004-Add-SRG091XW-Basic-Board-Support.patch \
		file://0005-Modify-The-Thermal-Temperature-Thresholds-85C-102C.patch \
		file://0006-Using-EEPROM-to-support-multiple-DDR.patch \
		file://0007-Add-Support-For-Winbond-512M-DRAM.patch \
"
