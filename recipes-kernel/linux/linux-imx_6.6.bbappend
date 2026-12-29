FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
        file://0001-Add-Quectel-SRG091X-SRG091XW-Boards-Basic-Support.patch \
        file://0002-Add-Support-For-Can1-Interface.patch \
        file://0003-Support-PTN5150-And-Modify-Its-Driver-To-Support-Shared-Interrupts.patch \
        file://0004-Modify-The-Thermal-Temperature-Thresholds-85C-To-102C.patch \
        file://0005-Add-Spidev-Node-For-Thread-Usage-In-SRG091X.patch \
        file://0006-Update-FEC-Rest-Pin-Change-USB-CC-I2C.patch \
        file://0007-Add-RGB-panel.patch \
        file://0008-Compile-Ptn5150-Driver-Into-Kernel-Add-Pwr-En-Node.patch \
        file://0010-Enable-bt-sco-Sound-Card.patch \
        file://0011-Enable-PDM-Microphone.patch \
        file://0012-Making-sure-3v3_power_enabled_and_fullfill_the_dts.patch \
        file://0015-Add-Support-For-PL2303-driver.patch \
        file://0017-add-rtc-rx8130-driver-config.patch \
        file://0018-Add-Ble-Signalling-Test-Config.patch \
        file://0019-Add-Support-For-512MB-DDR.patch \
"
