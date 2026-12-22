#!/bin/bash
set -euo pipefail

detect_distro() {
    local distro=""
    if [ -f /etc/os-release ]; then
        . /etc/os-release

        case "$ID" in
            arch|manjaro|endeavouros|cachyos)
                distro="arch"
                ;;
            debian|ubuntu|linuxmint|pop)
                distro="debian"
                ;;
            fedora|rhel|centos|rocky|alma)
                distro="fedora"
                ;;
            opensuse*|sles|suse)
                distro="suse"
                ;;
            nixos)
                distro="nixos"
                ;;
        esac

        if [ -z "$distro" ] && [ -n "${ID_LIKE:-}" ]; then
            case "$ID_LIKE" in
                *arch*)
                    distro="arch"
                    ;;
                *debian*|*ubuntu*)
                    distro="debian"
                    ;;
                *fedora*|*rhel*|*centos*)
                    distro="fedora"
                    ;;
                *suse*)
                    distro="suse"
                    ;;
            esac
        fi

        [ -z "$distro" ] && distro="${ID:-unknown}"
    else
        distro="unknown"
    fi
    echo "$distro"
}

run_as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}

install_debian() {
    echo "Detected Debian-based distro. Installing Bramble via APT..."
    curl -fsSL https://apt.bramble.sh/keys.asc | run_as_root tee /usr/share/keyrings/bramble-keyring.asc > /dev/null
    curl -fsSL https://apt.bramble.sh/bramble.sources | run_as_root tee /etc/apt/sources.list.d/bramble.sources > /dev/null
    run_as_root apt update
    run_as_root apt install -y bramble
}

install_fedora() {
    echo "Detected Fedora-based distro. Installing Bramble via DNF..."
    curl -fsSL https://apt.bramble.sh/rpm/bramble.repo | run_as_root tee /etc/yum.repos.d/bramble.repo > /dev/null
    run_as_root dnf install -y bramble
}

install_suse() {
    echo "Detected SUSE-based distro. Installing Bramble via zypper..."
    if ! grep -qs 'https://apt.bramble.sh/rpm' /etc/zypp/repos.d/*.repo 2>/dev/null; then
        run_as_root zypper --non-interactive addrepo https://apt.bramble.sh/rpm/bramble.repo
    fi
    run_as_root zypper --non-interactive --gpg-auto-import-keys install -y bramble
}

install_nixos() {
    echo "Detected NixOS. Installing Bramble via Nix..."
    if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        sudo -u "$SUDO_USER" -H nix profile install github:bramble-sh/bramble
    else
        nix profile install github:bramble-sh/bramble
    fi
}

install_appimage() {
    echo "Installing Bramble via AppImage..."

    local tag version arch asset url sums_url tmp_dir
    tag="$(curl -fsSIL -o /dev/null -w '%{url_effective}' https://bramble.sh/latest/desktop | sed 's#.*/tag/##')"
    case "$tag" in
        *-desktop)
            ;;
        *)
            echo "Could not determine the latest Bramble desktop release" >&2
            exit 1
            ;;
    esac

    version="${tag%-desktop}"
    case "$(uname -m)" in
        x86_64|amd64)
            arch="amd64"
            ;;
        aarch64|arm64)
            arch="aarch64"
            ;;
        *)
            echo "Unsupported architecture: $(uname -m)" >&2
            exit 1
            ;;
    esac

    asset="Bramble_${version}_${arch}.AppImage"
    url="https://github.com/bramble-sh/bramble/releases/download/${tag}/${asset}"
    sums_url="https://github.com/bramble-sh/bramble/releases/download/${tag}/SHA256SUMS"

    tmp_dir="$(mktemp -d)"
    trap 'rm -rf "$tmp_dir"' EXIT

    curl -fsSL -o "$tmp_dir/$asset" "$url"
    curl -fsSL -o "$tmp_dir/SHA256SUMS" "$sums_url"
    (
        cd "$tmp_dir"
        grep -F "  $asset" SHA256SUMS | sha256sum -c -
    )

    run_as_root install -d /opt/bramble /usr/local/bin
    run_as_root install -m 0755 "$tmp_dir/$asset" /opt/bramble/bramble-desktop.AppImage
    run_as_root ln -sf /opt/bramble/bramble-desktop.AppImage /usr/local/bin/bramble-desktop

    cat > "$tmp_dir/Bramble.desktop" <<'EOF'
[Desktop Entry]
Categories=
Comment=Password manager
Exec=/opt/bramble/bramble-desktop.AppImage
StartupWMClass=bramble-desktop
Icon=bramble-desktop
Name=Bramble
Terminal=false
Type=Application
EOF
    run_as_root install -Dm644 "$tmp_dir/Bramble.desktop" /usr/share/applications/Bramble.desktop

    if curl -fsSL -o "$tmp_dir/bramble-desktop.png" "https://raw.githubusercontent.com/bramble-sh/bramble/${tag}/clients/desktop/src-tauri/icons/128x128.png"; then
        run_as_root install -Dm644 "$tmp_dir/bramble-desktop.png" /usr/share/icons/hicolor/128x128/apps/bramble-desktop.png
    fi
}

if command -v bramble-desktop >/dev/null 2>&1; then
    echo "Bramble is already installed"
    exit 0
fi

distro="$(detect_distro)"

case "$distro" in
    debian)
        install_debian
        ;;
    fedora)
        install_fedora
        ;;
    suse)
        install_suse
        ;;
    nixos)
        install_nixos
        ;;
    *)
        install_appimage
        ;;
esac
