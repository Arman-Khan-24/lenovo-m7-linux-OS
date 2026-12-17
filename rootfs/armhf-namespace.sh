# Source inside a private user, mount and PID namespace.
armhf_setup() {
    local work=$1 qemu=$2 device
    root=$work/root
    mount -t tmpfs -o mode=0755 tmpfs "$work"
    mkdir -p "$work/binfmt" "$root"
    mount -t binfmt_misc binfmt_misc "$work/binfmt"
    # ELF32 little-endian ARM, matching executable and PIE headers.
    printf ':m7-arm:M::\\x7fELF\\x01\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00\\x28\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:%s:OCF\n' "$qemu" > "$work/binfmt/register"
}

armhf_mount_runtime() {
    local device
    mkdir -p "$root/dev" "$root/proc"
    for device in null zero random urandom; do
        touch "$root/dev/$device"
        mount --bind "/dev/$device" "$root/dev/$device"
    done
    mount -t proc proc "$root/proc"
}
