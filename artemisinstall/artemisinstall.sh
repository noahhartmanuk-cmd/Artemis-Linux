#!/bin/bash

no_use_root_flag=0
accept_loop_devices_flag=0
bypass_mount_check_flag=0
pretend_flag=0

for arg in "$@"; do
	if [ "$arg" == "--no-use-root" ]; then
		echo -e "\033[0;31mYou have bypassed the root check and this WILL stop the programme from working correctly (in most scenarios, there are a VERY small number of cases where this will work)!\033[0m"
		no_use_root_flag=1
	elif [ "$arg" == "--accept-loop-devices" ]; then
		echo -e "\033[0;31mYou have chosen to show loop devices this may be risky if you are in an environment that uses virtual disks!\033[0m"
		accept_loop_devices_flag=1
	elif [ "$arg" == "--bypass-mount-check" ]; then
		echo -e "\033[0;31mYou have chosen to bypass the check that there are no mountpoints on the install media, if there are artemisinstaller may cause errors in your system\033[0m"
		bypass_mount_check_flag=1 
	elif [ "$arg" == "--pretend" ]; then
		echo -e "\033[0;31mYou have chosen to do a pretend install, this will not actually install anything onto the selected disk but with this you can play around with the preferences risk-free, this will also skip the root check so you may run this not as superuser\033[0m" 
		pretend_flag=1
		no_use_root_flag=1
		bypass_mount_check_flag=1
	else
		echo -e "\033[0;31mThe argument \"$arg\" is not recognised!\033[0m"
		exit 1
	fi
done

if ! [ "$pretend_flag" -eq 1 ]; then 
	if ! command -v gpg >/dev/null 2>&1; then
		echo "You do not have gpg installed, install it and try again"
		exit 1
	fi


	if ! command -v uuidgen >/dev/null 2>&1; then
		echo "You do not have uuidgen installed, install it and try again"
		exit 1
	fi


	if ! command -v wget >/dev/null 2>&1; then
		echo "You do not have wget installed, install it and try again"
		exit 1
	fi


	if ! command -v chroot >/dev/null 2>&1; then
		echo "You do not have chroot installed, install it and try again"
		exit 1
	fi


	if ! command -v sfdisk >/dev/null 2>&1; then
		echo "You do not have sfdisk installed, install it and try again"
		exit 1
	fi
fi



version_num="0.3"
min_disk_size=10
min_disk_size_bytes=$((min_disk_size * 1073741824))
skip=0
is_mounted=0


if (( EUID != 0 )) && [[ "$no_use_root_flag" -eq 0 ]]; then
	printf "\033[0;31mYou are not running this as root\nto bypass this check use the --no-use-root flag\n\033[0m"
	exit 1
fi

if [ -f /tmp/artemisinstaller.conf ]; then

	mapfile -t conf_file_arr < <(cat /tmp/artemisinstaller.conf)

	install_media=${conf_file_arr[0]} 
	is_part=${conf_file_arr[1]}
	disk=${conf_file_arr[2]}
	tz_path=${conf_file_arr[3]}
	selected_locale=${conf_file_arr[4]}
	username=${conf_file_arr[5]}
	offensive=${conf_file_arr[6]}
	hostname=${conf_file_arr[7]}
	comp_kernel=${conf_file_arr[8]}
	last_line_check=${conf_file_arr[9]}

	if [ -f "$install_media" ]; then
		printf "\033[0;31m%s does not exist you may struggle trying to install an OS to something that doesn't exist :)\n\033[0m"
		exit 1
	fi

	if [[ "$last_line_check" == "#CREATED WITH ARTEMISINSTALL" && "${#conf_file_arr[@]}" -eq "10" ]]; then
		while
			printf "The config file for the last session was found at /tmp/artemisinstaller.conf do you wish to use that for info (press i to see contents of file) (disks, locales, timezone...) (Y/n):"
			read use_conf
			if [[ "$use_conf" == "Y" || "$use_conf" == "y" ]]; then
				mapfile -t total_parts < <(lsblk "$install_media" --noheadings --output PATH)

				if [ "$bypass_mount_check_flag" == 0 ]; then
					for part in "${total_parts[@]}"; do
						mapfile -t mountpoints < <(findmnt --raw --noheadings -o TARGET "$part")
						for mountpoint in "${mountpoints[@]}"; do
							printf "\033[0;31mYour selected disk: %s has a mountpoint at: %s\nUnmount all mountpoints and try again!\n\033[0m" "$part" "$mountpoint"
							is_mounted=1
						done
					done
					if [ "$is_mounted" -eq 1 ]; then
						exit 1
					fi
				fi
				skip=1	
			elif [[ "$use_conf" == "i" || "$use_conf" == "I" ]]; then
				cat /tmp/artemisinstaller.conf
			fi

			[[ "$use_conf" ==  "i" || "$use_conf" == "I" ]]
		do true; done
	fi
fi

read_only_num() {   #Soo much of the program needed to just be indexes I created a function
	local prompt=$1
	local return_value=1
	local index=1
	while
		read -p "$prompt" return_value
		if [[ !($return_value =~ ^[1-9][0-9]*$) ]]; then
			printf "Please enter a valid number"
			for (( i=1; i<=index; i++)) do
				printf "(ㆆ_ㆆ)" #This is not a bug btw, this is my fruitless attempt at humor (ㆆ_ㆆ)
				local end=false
			done
			printf "\n"
		else 
			local end=true
		fi
		index=$(($index + 1))
		latest_num_return=$return_value

		[ $end == false ]
	do true; done
}

if [[ "$skip" == "0" ]]; then
	latest_num_return=0
	is_part=0

	if [ "$accept_loop_devices_flag" -eq 0 ]; then
		mapfile -t disks < <(lsblk --nodeps --noheadings --output PATH -Q 'TYPE=="disk"')
	else
		mapfile -t disks < <(lsblk --nodeps --noheadings --output PATH)
	fi
	#Intro
	printf "Welcome to the Artemis installer, the launchpad to Artemis linux!\nThis will now slowly guide you through the install process, step by step, without too much Gentoo jargon ദി(ᵔᗜᵔ)\n\n"

	#Disk Selection
	while
		
		printf "Type in the number of the disk that you want (if it is a partition that you want then you will get the option later\n"
		i=1

		for disk in "${disks[@]}"; do
			printf "%s: %s   %s\n" "$i" "$disk" "$(lsblk --noheadings --nodeps --output LABEL $disk)"
			i=$((1+$i))
		done

		read_only_num "Number: "
		disk_num=$latest_num_return

		[ $disk_num -gt ${#disks[@]} ]
	do true; done

	disk=${disks[(($disk_num - 1))]}

	if [ "$(lsblk "$disk" --noheadings --output PATH | grep "^/dev/" | wc -l)" -gt 1 ]; then
		mapfile -t parts < <(lsblk "${disks[(($disk_num - 1))]}" --noheadings --output PATH)
		while 
			printf "Type the number of the partition you want to use pick number 1 if you want to use the whole disk\n"

			i=1

			for part in "${parts[@]}"; do
			printf "%s: %s   %s\n" "$i" "$part" "$(lsblk --noheadings --nodeps --output LABEL $part)"
			i=$((1+$i))
			done

			read_only_num "Number: "
			part_num=$latest_num_return

			if [ $part_num -eq 1 ]; then #To check if the user picked the while disk
				is_part=0
			else
				is_part=1
			fi
				install_media="${parts[(($part_num -1))]}"

			[ $part_num -gt ${#parts[@]} ]
		do true; done
	else
		install_media="${disks[(($disk_num - 1))]}"
	fi
		
	media_size_bytes=$(lsblk --bytes --noheadings --nodeps --output  SIZE "$install_media")
	if (( media_size_bytes < min_disk_size_bytes )); then
		media_size=$((media_size_bytes / 1073741824))
		printf "\e[0;31mYour chosen disk %s is only %sG, Please choose a disk larger than %sG then try again" "$install_media" "$media_size" "$min_disk_size"
		exit 1
	fi


	mapfile -t total_parts < <(lsblk "$install_media" --noheadings --output PATH)

	if [ "$bypass_mount_check_flag" == 0 ]; then
		for part in "${total_parts[@]}"; do
			mapfile -t mountpoints < <(findmnt --raw --noheadings -o TARGET "$part")
			for mountpoint in "${mountpoints[@]}"; do
				is_mounted=1
				printf "\033[0;31mYour selected disk: %s has a mountpoint at: %s\nUnmount all mountpoints and try again!\n\033[0m" "$part" "$mountpoint"
			done
		done
		if [ "$is_mounted" -eq 1 ]; then
			exit 1
		fi
	fi

	#Selecting Locales, TZ, Mirrors

	mapfile -t zi_contents < <(ls /usr/share/zoneinfo/* -1d)

	while
		i=1
	
		(printf "Find the index that your timezone is within, press q to exit less then type it into the prompt\n"
		for zi_dir in "${zi_contents[@]}"; do
			zi_name=${zi_dir#/usr/share/zoneinfo/}
			zi_name=${zi_name%/}
			printf "%s: %s\n" "$i" "$zi_name"
			i=$((i+1))
		done) | less

		read_only_num "What is your timezone's index: "
		tz_num=$latest_num_return

		[ $tz_num -gt "${#zi_contents[@]}" ]
	do true; done

	if [ -d "${zi_contents[(($tz_num - 1))]}" ]; then

		mapfile -t zi_group < <(ls -1 "${zi_contents[(($tz_num - 1))]}")
		
		while
			i=1
			
			(printf "You will now have the choice of which region you want within that area, find your index\npress q to exit less then type your index into the prompt\n"
			for tz in "${zi_group[@]}"; do
				tz_name=${tz#"${zi_contents[(($tz_num - 1))]}"}
				printf "%s: %s\n" "$i" "$tz_name"
				i=$(($i + 1))
			done) | less

			read_only_num "Timezone: "
			tz_sub_num=$latest_num_return

			tz_path="${zi_contents[(($tz_num -1))]}/${zi_group[((tz_sub_num -1))]}"

			[ $tz_sub_num -gt "${#zi_group[@]}" ]
		do true; done
	else
		tz_path="${zi_contents[(($tz_num - 1))]}"
	fi
	printf "Your selected timezone was: %s\n" "$tz_path"

	#Selecting Locales

	mapfile -t avaliable_locales < <(cat /usr/share/i18n/SUPPORTED)

	i=1

	while 
		(printf "Find your index, press q then type your index into the prompt :Þ"
		for locale in "${avaliable_locales[@]}"; do
			printf "%s: %s\n" "$i" "$locale"
			i=$(($i + 1))
		done) | less
		read_only_num "Number: " locale_num
		locale_num=$latest_num_return

		[ $locale_num -gt "${#avaliable_locales[@]}" ]
	do true; done

	selected_locale="${avaliable_locales[(($locale_num - 1))]}"

	printf "Your selected locale was: %s\n" "$selected_locale"

	read -p "What do you want your hostname to be?: " hostname

	read -p "Do you want to compile the kernel (saying yes may take a lot longer) (Y/n): " comp_kernel

	if [[ "$comp_kernel" == "Y" || "$comp_kernel" == "y" ]]; then
		comp_kernel=1
	else
		comp_kernel=0
	fi
fi

while
	printf "What do you want the root password to be?:\n"
	read -s rootpass
	printf "Repeat, for safety : )\n"
	read -s rootpass_check
	[ "$rootpass" != "$rootpass_check" ]
do true; done

if [[ "$skip" == "0" ]]; then
	read -p "What do you want your username to be?: " username
fi

while
	printf "What do you want %s's password to be?:\n" "$username"
	read -s userpass
	printf "Repeat, for safety : )\n"
	read -s userpass_check
	[ "$userpass" != "$userpass_check" ]
do true; done

if [[ "$skip" == "0" ]]; then
	read -p "What do you want the name in the bootloader to be?, I recomend 'Artemis :)'?: " bootloader_title

	read -p "Do you want your system to be offensive? (e.g. instults when you type your password in wrong) (Y/n): " offensive

	if [[ "$offensive" == "y" || "$offensive" == "Y" ]]; then
		offensive="offensive"
	else
		offensive="-offensive"
	fi	
fi

printf "\n\n\e[0;32mYou are going to install gentoo to %s\nYour timezone is %s\nYour locale is set to %s\nYour username is %s\n\n\033[0m" "$install_media" "${tz_path#/usr/share/zoneinfo/}" "$selected_locale" "$username"

printf "Are you sure you want to erase data and install Gentoo onto %s? (Y/n):" "$install_media"
read disk_check

if [[ "$disk_check" != "y" && "$disk_check" != "Y" ]]; then
	printf "Aborting Ascent..."
	exit 1
fi 

	#Mirrorselect will be called in the on-first-boot setup wizard
if [[ "$skip" == "0" ]]; then

	rm /tmp/artemisinstaller.conf

	cat <<-EOF > /tmp/artemisinstaller.conf
	$install_media
	$is_part
	$disk
	$tz_path
	$selected_locale
	$username
	$offensive
	$hostname
	$comp_kernel
	#CREATED WITH ARTEMISINSTALL
	EOF
fi

pass_dir=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 16)

cat <<EOF > /tmp/$pass_dir
$rootpass
$userpass
EOF

if [ ! "$pretend_flag" -eq 1 ]; then
	artemisinstaller /tmp/artemisinstaller.conf "$pass_dir"
fi

echo "Thank you for using artemisinstall, I hope you enjoy using Gentoo!, happy compiliation"