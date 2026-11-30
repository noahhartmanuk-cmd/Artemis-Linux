timezone=$1
locale=$2
comp_kernel=$3

source /etc/profile

emerge-webrsync

dispatch-conf

yes | emerge --oneshot app-portage/cpuid2cpuflags 
if ! [ "$?" -eq 0 ]; then
    exit 2
fi
yes | emerge sys-kernel/linux-firmware
if ! [ "$?" -eq 0 ]; then
    exit 2
fi
yes | emerge sys-firmware/sof-firmware
if ! [ "$?" -eq 0 ]; then
    exit 2
fi

echo "$(cpuid2cpuflags)" > /etc/portage/package.use/00cpu-flags

ln "..$timezone" /etc/localtime

echo $locale >> /etc/locale.gen

locale-gen

echo "LANG=\"$locale\"" >> /etc/env.d/02locale

echo "It works!"

mkdir -p /etc/cmdline.d
mkdir -p /etc/kernel
printf "quiet splash" >> /etc/kernel/cmdline
ln -s /etc/kernel/cmdline /etc/cmdline.d/00-installkernel.conf

cat <<EOF > /etc/portage/package.use/systemd-boot
sys-apps/systemd-utils boot kernel-install
sys-kernel/installkernel systemd systemd-boot dracut
EOF

dispatch-conf

yes | emerge sys-kernel/installkernel
if ! [ "$?" -eq 0 ]; then
    exit 2
fi

if [ "$comp_kernel" -eq 0 ]; then 
    yes | emerge sys-kernel/gentoo-kernel-bin
else
    yes | emerge sys-kernel/gentoo-kernel
fi

if [ ! "$?" -eq 0 ]; then
    exit 1
fi

cat <<EOF >> /etc/portage/make.conf
USE="-systemd -grub -X -gnome -kde -plasma systemd-boot dist-kernel bluetooth pulseaudio wayland wifi usb networkmanager $offensive"
EOF

yes | emerge net-misc/networkmanager
if [ ! "$?" -eq 0 ]; then
    echo "It was NM"
    exit 1
fi
rc-update add NetworkManager default

echo "$rootpass" | passwd --stdin

yes | emerge net-misc/chrony
rc-update add chronyd default

yes | emerge sys-apps/systemd-utils
bootctl install

exit