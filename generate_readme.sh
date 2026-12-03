#!/usr/bin/env bash
set -euo pipefail

source "ci/env.sh"

image_suffix_for() {
    local os="$1"
    local version="$2"

    printf '%s-%s' "$os" "$version"
}

pretty_os_label() {
    local os="$1"
    local version="$2"

    case "$os" in
        ubuntu) printf 'Ubuntu %s' "$version" ;;
        fedora) printf 'Fedora %s' "$version" ;;
        almalinux) printf 'AlmaLinux %s' "$version" ;;
        debian) printf 'Debian %s' "$version" ;;
        archlinux) printf 'Arch Linux %s' "$version" ;;
        *) printf '%s %s' "$os" "$version" ;;
    esac
}

arch_support() {
    local os="$1"
    local architecture="$2"

    if [[ "$os" == "archlinux" && "$architecture" == "arm64" ]]; then
        printf 'no'
    else
        printf 'yes'
    fi
}

image_mode() {
    local os="$1"
    local version="$2"

    if [[ "$os" == "almalinux" && "$version" == 10* ]]; then
        printf 'batch'
    else
        printf 'batch + noVNC'
    fi
}

print_image_table() {
    local geant4_version="$1"

    cat <<'EOF'
| Base image | Registry tag | Modes | `amd64` | `arm64` |
| --- | --- | --- | :---: | :---: |
EOF

    local os_version os version label suffix mode amd64 arm64
    for os_version in "${OS_VERSIONS[@]}"; do
        os="${os_version%%=*}"
        version="${os_version#*=}"
        label="$(pretty_os_label "$os" "$version")"
        suffix="$(image_suffix_for "$os" "$version")"
        mode="$(image_mode "$os" "$version")"
        amd64="$(arch_support "$os" amd64)"
        arm64="$(arch_support "$os" arm64)"

        printf '| %s | `ghcr.io/gemc/g4install:%s-%s` | %s | %s | %s |\n' \
            "$label" "$geant4_version" "$suffix" "$mode" "$amd64" "$arm64"
    done
}

print_binary_packages() {
    local image="$1"
    local version="$2"
    local prefix="$3"
    local packages
    local -a package_array

    packages="$(python3 ci/binary_packages.py --image "$image" --tag "$version")"
    read -r -a package_array <<< "$packages"

    printf '%s' "$prefix"
    local index
    for index in "${!package_array[@]}"; do
        if (( index % 5 == 0 )); then
            printf ' \\\n  '
        else
            printf ' '
        fi
        printf '%s' "${package_array[$index]}"
    done
    printf '\n'
}

print_binary_build_prerequisites() {
    local image="$1"

    case "$image" in
        fedora|almalinux)
            cat <<'EOF'
sudo dnf install -y make cmake gcc-c++ expat-devel zlib-devel qt6-qtbase-devel \
  mesa-libGL-devel mesa-libGLU-devel libX11-devel libXpm-devel libXft-devel \
  libXt-devel libXmu-devel libXrender-devel
EOF
            ;;
        ubuntu|debian)
            local qt_opengl=libqt6opengl6
            [[ "$image" == debian ]] && qt_opengl=libqt6opengl6-dev
            cat <<EOF
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \\
  make cmake g++ libexpat1-dev zlib1g-dev qt6-base-dev $qt_opengl \\
  libqt6openglwidgets6 qt6-base-dev-tools libgl1-mesa-dev libglu1-mesa-dev \\
  libx11-dev libxpm-dev libxft-dev libxt-dev libxmu-dev libxrender-dev
EOF
            ;;
        archlinux)
            cat <<'EOF'
sudo pacman -Syu --noconfirm --needed make cmake gcc expat zlib qt6-base \
  mesa glu libx11 libxpm libxft libxt libxmu libxrender
EOF
            ;;
        macos)
            cat <<'EOF'
xcode-select --install
brew install cmake
EOF
            ;;
    esac
}

print_binary_prerequisites() {
    local os_version image version label
    for os_version in fedora=44 almalinux=9.4 almalinux=10 ubuntu=24.04/26.04 \
        debian=13 archlinux=latest macos=26; do
        image="${os_version%%=*}"
        version="${os_version#*=}"
        label="$(pretty_os_label "$image" "$version")"
        [[ "$image" == macos ]] && label="macOS 26 (Apple Silicon)"
        printf '<details>\n<summary>%s</summary>\n\nRuntime dependencies:\n\n```shell\n' "$label"
        case "$image" in
            fedora|almalinux)
                if [[ "$image" == almalinux ]]; then
                    cat <<'EOF'
sudo dnf install -y 'dnf-command(config-manager)'
sudo dnf config-manager --set-enabled crb
EOF
                    [[ "$version" == 9* ]] && echo 'sudo dnf install -y almalinux-release-synergy'
                fi
                print_binary_packages "$image" "$version" "sudo dnf install -y --allowerasing"
                ;;
            ubuntu|debian)
                echo 'sudo apt-get update'
                print_binary_packages "$image" "$version" \
                    "sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends tzdata"
                ;;
            archlinux)
                cat <<'EOF'
sudo pacman-key --init && sudo pacman-key --populate
sudo pacman -Sy --noconfirm archlinux-keyring
EOF
                print_binary_packages "$image" "$version" "sudo pacman -Syu --noconfirm --needed"
                ;;
            macos)
                cat <<'EOF'
brew install qt
brew install --cask xquartz
EOF
                ;;
        esac
        printf '```\n\nTo compile examples, also install:\n\n```shell\n'
        print_binary_build_prerequisites "$image"
        printf '```\n\n</details>\n\n'
    done
}

print_source_prerequisites() {
    cat <<'EOF'
<details>
<summary>Fedora 44</summary>

```shell
sudo dnf install -y git make cmake gcc-c++ zsh environment-modules \
  expat-devel zlib-devel qt6-qtbase-devel \
  mesa-libGL-devel mesa-libGLU-devel libX11-devel libXpm-devel libXft-devel \
  libXt-devel libXmu-devel libXrender-devel
```

</details>

<details>
<summary>AlmaLinux 9.4</summary>

```shell
sudo dnf install -y 'dnf-command(config-manager)'
sudo dnf config-manager --set-enabled crb
sudo dnf install -y almalinux-release-synergy
sudo dnf install -y git make cmake gcc-c++ zsh environment-modules \
  expat-devel zlib-devel qt6-qtbase-devel \
  mesa-libGL-devel mesa-libGLU-devel libX11-devel libXpm-devel libXft-devel \
  libXt-devel libXmu-devel libXrender-devel
```

</details>

<details>
<summary>AlmaLinux 10</summary>

```shell
sudo dnf install -y 'dnf-command(config-manager)'
sudo dnf config-manager --set-enabled crb
sudo dnf install -y git make cmake gcc-c++ zsh environment-modules \
  expat-devel zlib-devel qt6-qtbase-devel \
  mesa-libGL-devel mesa-libGLU-devel libX11-devel libXpm-devel libXft-devel \
  libXt-devel libXmu-devel libXrender-devel
```

</details>

<details>
<summary>Ubuntu 24.04/26.04</summary>

```shell
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  git make cmake g++ zsh environment-modules libexpat1-dev zlib1g-dev \
  qt6-base-dev libqt6opengl6 libqt6openglwidgets6 qt6-base-dev-tools \
  libgl1-mesa-dev libglu1-mesa-dev libx11-dev libxpm-dev libxft-dev \
  libxt-dev libxmu-dev libxrender-dev
```

</details>

<details>
<summary>Debian 13</summary>

```shell
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  git make cmake g++ zsh environment-modules libexpat1-dev zlib1g-dev \
  qt6-base-dev libqt6opengl6-dev libqt6openglwidgets6 qt6-base-dev-tools \
  libgl1-mesa-dev libglu1-mesa-dev libx11-dev libxpm-dev libxft-dev \
  libxt-dev libxmu-dev libxrender-dev
```

</details>

<details>
<summary>macOS 26 (Apple Silicon - unfortunately Intel Macs are not supported)</summary>

Install the Xcode Command Line Tools first, then install the remaining dependencies with Homebrew:

```shell
xcode-select --install
brew install qt cmake modules
brew install --cask xquartz
export MODULESHOME="$(brew --prefix modules)"
source "$MODULESHOME/init/zsh"
```

</details>
EOF
}

render_template() {
    local geant4_version="$1"
    local image_suffix="$2"
    local line

    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line//@GEANT4_VERSION@/$geant4_version}"
        line="${line//@IMAGE_SUFFIX@/$image_suffix}"
        printf '%s\n' "$line"
    done
}

generate_readme() {
    local geant4_versions latest_geant4_version first_os_version first_os first_version first_suffix
    geant4_versions="$(get_geant4_tags)"
    latest_geant4_version="${geant4_versions%% *}"
    first_os_version="${OS_VERSIONS[0]}"
    first_os="${first_os_version%%=*}"
    first_version="${first_os_version#*=}"
    first_suffix="$(image_suffix_for "$first_os" "$first_version")"

    {
        cat <<'EOF' | render_template "$latest_geant4_version" "$first_suffix"
# g4install

[![Deploy images][deploy-badge]][deploy]
[![Linux tarballs][binary-tarballs-badge]][binary-tarballs]
[![macOS tarball][macos-tarball-badge]][macos-tarball]
[![Nightly release][nightly-badge]][nightly]
[![Registry cleanup][cleanup-badge]][cleanup]

`g4install` builds and manages [Geant4][geant4] with versioned [Environment Modules][modules]. It supports
side-by-side Geant4 installations, relocatable binary tarballs, and multi-architecture container images.

<br/>

## Table of contents

- [Highlights](#highlights)
- [Installation](#installation)
  - [Option 1: Build from scratch](#option-1-build-from-scratch)
  - [Option 2: Docker](#option-2-docker)
  - [Option 3: Binary installation](#option-3-binary-installation)
- [Open a new terminal](#open-a-new-terminal)
- [Compile and run a Geant4 example](#compile-and-run-a-geant4-example)
- [Switching Geant4 versions](#switching-geant4-versions)
- [Troubleshooting](#troubleshooting)

<br/>

## Highlights

- Install and switch between Geant4 versions.
- Build matched CLHEP and Xerces-C dependencies automatically.
- Use the same module layout on Linux and macOS.
- Pull CI-built Linux images for `amd64` and `arm64`.
- Download relocatable Linux and Apple Silicon tarballs from the rolling development release.

<br/>

# Installation

Choose one route, complete its numbered instructions, then continue to
[compiling and running an example](#compile-and-run-a-geant4-example).

| Route | Choose it when | Requirements |
| --- | --- | --- |
| Build from scratch | You need a local build or a custom Geant4 fork. | Compiler, build tools, headers |
| Docker | You want a ready-to-use environment with Geant4 and ROOT. | Docker and space for the image |
| Binary installation | You want local Geant4 without rebuilding it. | Matching OS/CPU and runtime libraries |

<a id="option-1-build-from-scratch"></a>

<details>
<summary><strong>Option 1: Build from scratch</strong></summary>

### Step 1. Source-build prerequisites

Building locally requires a C++ compiler, CMake, Git, Z shell, Environment Modules, Qt 6, X11/OpenGL headers,
expat, and zlib. The commands below match the libraries enabled by `install_geant4`.
Run the command for your operating system with an account that has administrative privileges.

EOF

        print_source_prerequisites

        cat <<'EOF' | render_template "$latest_geant4_version" "$first_suffix"

Start a new login shell after installing the prerequisites so that the `module` command is initialized.

### Step 2. Clone and register the modulefiles

The commands below install the repository in `$HOME/g4install`. Choose another absolute path if preferred.

```shell
git clone https://github.com/gemc/g4install.git "$HOME/g4install"
module use "$HOME/g4install/modules"
module avail geant4
```

Add the `module use` line to `.bashrc` or `.zshrc` to make the modulefiles available in future shells.

### Step 3. Install Geant4 @GEANT4_VERSION@

```shell
module load sim_system
install_geant4 @GEANT4_VERSION@
```

The installer builds CLHEP and Xerces-C when needed, downloads the Geant4 datasets, and installs everything
under `$HOME/g4install/<platform>/`. The build can take a while and requires several gigabytes of disk space.

### Step 4. Load and verify the installation

```shell
module load geant4/@GEANT4_VERSION@
geant4-config --version
command -v geant4-config
```

### Optional: Install from a custom Geant4 repository

Install Geant4 from a custom repository using its Git URL and a unique install name.
This also creates a module with the same name.

```shell
install_geant4 'ssh://git@github.com:7999/hello/hello-dev.git' hello-dev
module load geant4/hello-dev
geant4-config --version
```

The name selects both `<g4install>/<platform>/geant4/hello-dev` and the generated `geant4/hello-dev` module.
The installer clones the default branch and uses the CLHEP and Xerces-C versions specified by `geant4/dev`.
It creates the module only after a successful build and install.

Use `--ref` for a branch or tag and `--prefix` for a different absolute install path:

```shell
install_geant4 'git@github.com:hello/geant4.git' hello-custom \
  --ref my-branch --prefix "$HOME/software/geant4/hello-custom"
module load geant4/hello-custom
```

</details>

<a id="option-2-docker"></a>

<details>
<summary><strong>Option 2: Docker</strong></summary>

Images include Geant4 and ROOT and are published in the [GitHub Container Registry][registry]. All listed tags
support batch operation. AlmaLinux 10 is headless; the other images also provide VNC/noVNC visualization.

### Step 1. Docker prerequisites

Install [Docker Desktop](https://docs.docker.com/desktop/).

The supported images supply Geant4, its dependencies, and the build tools needed to compile and run
Geant4 examples and applications. Start Docker before running the commands below on the host.

### Step 2. Work directory

The `-v "$HOME/mywork:/work"` option mounts your host directory `~/mywork` at `/work` inside the container.
Save your source code, builds, and output under `/work` so they remain in `~/mywork` after the container
exits, even with `--rm`. The `-w /work` option starts the container in that directory.

Create the work directory:

```shell
mkdir -p "$HOME/mywork"
```

### Step 3. Start a container

Run an interactive login shell:

```shell
docker run --rm -it \
  -v "$HOME/mywork:/work" -w /work \
  ghcr.io/gemc/g4install:@GEANT4_VERSION@-@IMAGE_SUFFIX@ bash -li
```

Start the default noVNC desktop, then open <http://localhost:6080>:

```shell
docker run --rm -it \
  -v "$HOME/mywork:/work" -w /work \
  -p 6080:6080 -p 5900:5900 \
  -e X11VNC_PASSWORD=change-me \
  -e VNC_BIND=0.0.0.0 \
  -e GEOMETRY=1920x1200 \
  ghcr.io/gemc/g4install:@GEANT4_VERSION@-@IMAGE_SUFFIX@
```

> [!NOTE]
> Change the VNC password before exposing either port beyond your local machine.

### Supported images

EOF

        local geant4_version
        for geant4_version in $geant4_versions; do
            printf '##### Geant4 %s\n\n' "$geant4_version"
            print_image_table "$geant4_version"
            printf '\n'
            cat <<'EOF' | render_template "$geant4_version" "$first_suffix"
##### Special debug image

`ghcr.io/gemc/g4install:@GEANT4_VERSION@-ubuntu-26.04-debug` is a special image for debugging and profiling.
Geant4 and CLHEP are built with debug symbols using `RelWithDebInfo`, which keeps optimization enabled.
It supports batch and VNC/noVNC operation, is available for `amd64` only, and has no binary tarball.
On `arm64` hosts, use `--platform=linux/amd64` with emulation:

```shell
docker run --rm -it --platform=linux/amd64 \
  -v "$HOME/mywork:/work" -w /work \
  ghcr.io/gemc/g4install:@GEANT4_VERSION@-ubuntu-26.04-debug bash -li
```

EOF
        done

        cat <<'EOF' | render_template "$latest_geant4_version" "$first_suffix"


</details>

<a id="option-3-binary-installation"></a>

<details>
<summary><strong>Option 3: Binary installation</strong></summary>

CI publishes relocatable tarballs to the rolling [development release][dev-release]. Choose the archive matching
your OS and CPU architecture.

### Step 1. Binary-installation prerequisites

Install the shared-library dependencies below before using a tarball. These lists are generated from
`ci/binary_packages.py`, the runtime-package source of truth used by CI. Run the command for your operating
system with an account that has administrative privileges.

Each platform lists runtime dependencies first, followed by the compiler, CMake, Make, and development
headers needed to compile examples in Step 2. CLHEP and Xerces-C are included in the archive;
Environment Modules is not required for this route. On macOS, Qt and XQuartz also supply development
headers; install the Xcode Command Line Tools and CMake for compilation.

EOF

        print_binary_prerequisites

        cat <<'EOF' | render_template "$latest_geant4_version" "$first_suffix"
### Step 2. Download the archive

Open the assets in the [development release][dev-release] and select the archive for your platform.
Linux filenames include the distribution and release; use the matching OS from the supported-images table.
The debug image has no binary archive. The macOS archive is built for macOS 26 on Apple Silicon;
its filename also includes the compiler version used by CI.

| Platform | Archive filename pattern |
| --- | --- |
| Linux | `geant4-<version>-<distribution>-<release>-<arch>.tar.gz` |
| macOS | `geant4-<version>-macosx26-clang<major>-arm64.tar.gz` |

Check your CPU with `uname -m`: `x86_64` maps to Linux archive suffix `amd64`; `aarch64` and `arm64` map to
`arm64`. Arch Linux archives are available for `amd64` only.

For example, download the Ubuntu 24.04 archive for `amd64` below. On another platform, replace `archive` with
the exact filename from the release assets before running `curl`.

```shell
archive="geant4-@GEANT4_VERSION@-ubuntu-24.04-amd64.tar.gz"
curl -fL -o "$archive" "https://github.com/gemc/g4install/releases/download/dev/$archive"
```

### Step 3. Extract and activate the installation

Extract the archive into an empty directory, install the Geant4 datasets, and source the generated environment
file:

```shell
mkdir -p "$HOME/geant4-@GEANT4_VERSION@"
tar -xzf "$archive" \
  -C "$HOME/geant4-@GEANT4_VERSION@" --strip-components=1
cd "$HOME/geant4-@GEANT4_VERSION@"
./install_geant4_data.sh
source ./geant4.env
geant4-config --version
```

Dataset installation downloads several gigabytes; set `GEANT4_DATA_BASE_URL` only when using an approved mirror.

</details>

<br/>

# Open a new terminal

According to the installation, follow these instructions to open a new terminal with the Geant4 environment.

<a id="source-installation"></a>

<details>
<summary><strong>Source installation</strong></summary>

On macOS with Z shell (change it for bash), initialize Homebrew's module package first if needed. I suggest you add these
to your .<shell>rc file.

```shell
export MODULESHOME="$(brew --prefix modules)"
source "$MODULESHOME/init/zsh"
```

After Environment Modules is initialized, register the modulefiles and load Geant4 again:

```shell
module use "$HOME/g4install/modules"
module load geant4/@GEANT4_VERSION@
geant4-config --version
```

Add the appropriate initialization and `module use` commands to your shell configuration, in that order,
to make them available in future terminals.

</details>

<a id="binary-installation"></a>

<details>
<summary><strong>Binary installation</strong></summary>

Source the environment from the directory where you extracted the archive:

```shell
source "$HOME/geant4-@GEANT4_VERSION@/geant4.env"
geant4-config --version
```

The downloaded datasets remain installed; you do not need to download them again for each terminal.

</details>

<a id="docker"></a>

<details>
<summary><strong>Docker</strong></summary>

Run the same container command again with the same host-directory mount:

```shell
docker run --rm -it \
  -v "$HOME/mywork:/work" -w /work \
  -p 6080:6080 -p 5900:5900 \
  -e X11VNC_PASSWORD=change-me \
  -e VNC_BIND=0.0.0.0 \
  -e GEOMETRY=1920x1200 \
  ghcr.io/gemc/g4install:@GEANT4_VERSION@-@IMAGE_SUFFIX@
```

Your files reappear under `/work`. For visualization, use the noVNC command from the Docker installation
section with the same mount instead.

<br/>

</details>

<br/>

# Compile and run a Geant4 example

Open a new terminal according to your installation.

### Step 1. Compile B5

Compile the bundled B5 example in a separate build directory:

```shell
cmake -S "$G4INSTALL/share/Geant4/examples/basic/B5" -B build_B5 \
  -DCMAKE_PREFIX_PATH="$G4INSTALL;$CLHEP_BASE_DIR;$XERCESCROOT"
cmake --build build_B5 --parallel 4
```

### Step 2. Run in batch mode

Run from the build directory so B5 can find the macros copied there by CMake:

```shell
cd build_B5
./exampleB5 run1.mac
```

The macro runs four short simulations with three events each, then returns to the shell. Successful output
includes event summaries and writes ROOT analysis files in the build directory.

### Step 3. Run interactively with visualization

From the same build directory, start B5 without a macro argument:

```shell
./exampleB5
```

This opens the visualization interface. Enter `/run/beamOn 3` in its command prompt to simulate three events.
A source or binary installation needs a graphical session; on macOS, start XQuartz for X11 viewers.
With Docker, use a terminal inside the noVNC desktop started in Step 1. AlmaLinux 10 supports batch mode only.

<br/>

# Switching Geant4 versions

For source installations, installed versions coexist in separate directories. The example below assumes
both versions are installed. Use explicit old and new module names when switching:

```shell
module load geant4/11.3.2

module switch geant4/@GEANT4_VERSION@

module switch geant4/hello-dev
```

<br/>

# Troubleshooting

### `module: command not found`

Start a new login shell after installing Environment Modules. If the command is still unavailable, initialize
the package explicitly using the path supplied by your distribution or Homebrew.

### `module avail geant4` shows nothing

Register the repository's `modules` directory, not the repository root:

```shell
module use "$HOME/g4install/modules"
module avail geant4
```

### The wrong Geant4 version is active

Reset the module environment and load the desired version:

```shell
module purge
module use "$HOME/g4install/modules"
module load geant4/@GEANT4_VERSION@
module list
geant4-config --version
```


Supported Geant4 versions are defined in `ci/env.sh` by `supported_g4_versions`; put the default version first.
The generator uses that version in the installation examples and renders image tables for every supported
version. Runtime package lists come from `ci/binary_packages.py`.

[binary-tarballs]: https://github.com/gemc/g4install/actions/workflows/binary_tarballs.yml
[binary-tarballs-badge]: https://github.com/gemc/g4install/actions/workflows/binary_tarballs.yml/badge.svg
[cleanup]: https://github.com/gemc/g4install/actions/workflows/cleanup.yml
[cleanup-badge]: https://github.com/gemc/g4install/actions/workflows/cleanup.yml/badge.svg
[deploy]: https://github.com/gemc/g4install/actions/workflows/deploy.yml
[deploy-badge]: https://github.com/gemc/g4install/actions/workflows/deploy.yml/badge.svg
[dev-release]: https://github.com/gemc/g4install/releases/tag/dev
[geant4]: https://geant4.web.cern.ch
[macos-tarball]: https://github.com/gemc/g4install/actions/workflows/macos_tarball.yml
[macos-tarball-badge]: https://github.com/gemc/g4install/actions/workflows/macos_tarball.yml/badge.svg
[modules]: https://modules.readthedocs.io
[nightly]: https://github.com/gemc/g4install/actions/workflows/dev_release.yml
[nightly-badge]: https://github.com/gemc/g4install/actions/workflows/dev_release.yml/badge.svg
[registry]: https://github.com/gemc/g4install/pkgs/container/g4install
EOF
    } > README.md
}

generate_readme
