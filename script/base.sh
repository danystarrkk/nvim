#!/usr/bin/env bash
#
# nvim-setup: cross-distro dependency installer for this Neovim config.
#
# Design:
#   - One data table maps every tool to its per-distro-family package candidates.
#   - Candidate names are validated against the *live* repository of the local
#     package manager (pacman -Si, apt-cache show, dnf list, ...), so a wrong or
#     renamed package never aborts an install: the next candidate is tried, and
#     if none exists the tool is reported instead of silently breaking.
#   - Distribution detection uses /etc/os-release ID *and* ID_LIKE, so
#     derivatives (Pop, Mint, EndeavourOS, CachyOS, Nobara, ...) resolve to the
#     right family even when their ID is not explicitly listed.
#
# Exit codes:
#   0 success, 1 required tool missing after install/verify, 2 fatal error.
#
set -uo pipefail

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

die() {
  log_error "$*"
  exit 2
}

# ---------------------------------------------------------------------------
# Configuration and state
# ---------------------------------------------------------------------------
DRY_RUN=false
VERBOSE=false
ASSUME_YES=false
SKIP_NPM_GLOBAL=false
NO_OPTIONAL=false
CHECK_ONLY=false
PROFILE=""

NVIM_CONFIG_DIR="${NVIM_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/nvim}"
LOG_FILE="${NVIM_SETUP_LOG:-/tmp/nvim-setup-$(date +%Y%m%d-%H%M%S).log}"

DISTRO_ID="unknown"
DISTRO_ID_LIKE=""
DISTRO_PRETTY="unknown"
DISTRO_FAMILY="unknown"

NPM_ROOT_G=""
NEED_SUDO=false

# tool|level|command|family=cand+cand,default=cand
#   level: required = must install + verify fails if missing
#          optional = install unless --no-optional, verify only warns
#          check    = verify only, never installed by this script
readonly TOOLS_SPEC=(
  "git|required|git|default=git"
  "gcc|required|gcc|default=gcc"
  "make|required|make|default=make"
  "unzip|required|unzip|default=unzip"
  "curl|required|curl|default=curl"
  "ripgrep|required|rg|default=ripgrep"
  "fd|required|fd|debian=fd-find,arch=fd,rhel=fd,suse=fd,alpine=fd,void=fd,nixos=fd,gentoo=dev-util/fd,default=fd"
  "python3|required|python3|arch=python,debian=python3,rhel=python3,suse=python3,alpine=python3,void=python3,nixos=python3,gentoo=dev-lang/python,default=python3"
  "pip|required|pip3|debian=python3-pip,arch=python-pip,rhel=python3-pip,suse=python3-pip,alpine=py3-pip,void=python3-pip,nixos=python3Packages.pip,gentoo=dev-python/pip,default=python3-pip"
  "venv|required|python3|debian=python3-venv,arch=python,rhel=python3,suse=python3,alpine=python3,void=python3,nixos=python3,gentoo=dev-lang/python,default=python3-venv"
  "go|required|go|debian=golang-go,rhel=golang,suse=go,alpine=go,void=go,nixos=go,gentoo=dev-lang/go,arch=go,default=go"
  "php|required|php|debian=php-cli,rhel=php-cli,suse=php8,alpine=php83+php82+php8,void=php,arch=php,nixos=php,gentoo=dev-lang/php,default=php-cli"
  "composer|required|composer|debian=composer,arch=composer,rhel=composer,suse=composer,alpine=composer,void=composer8.3+composer,nixos=composer,gentoo=dev-php/composer,default=composer"
  "cargo|required|cargo|arch=rust,void=rust,alpine=cargo,debian=cargo,rhel=cargo,suse=cargo,nixos=cargo,gentoo=dev-lang/rust,default=cargo"
  "rustc|required|rustc|arch=rust,void=rust,alpine=rust,debian=rustc,rhel=rustc,suse=rust,nixos=rustc,gentoo=dev-lang/rust,default=rustc"
  "clang|required|clang|default=clang"
  "llvm|required|llvm-config|alpine=llvm18+llvm17,default=llvm"
  # tree-sitter CLI: required by nvim-treesitter on the main branch to compile
  # parsers from grammar definitions.
  "tree-sitter|required|tree-sitter|arch=tree-sitter-cli,rhel=tree-sitter-cli,debian=tree-sitter-cli,suse=tree-sitter-cli,alpine=tree-sitter-cli,void=tree-sitter-cli,nixos=tree-sitter,default=tree-sitter-cli"
  "node|check|node|default=node"
  "npm|check|npm|default=npm"
  "nvim|check|nvim|default=nvim"
  "wl-clipboard|optional|wl-copy|default=wl-clipboard"
  "lazygit|optional|lazygit|default=lazygit"
  "fzf|optional|fzf|default=fzf"
  "bottom|optional|btm|default=bottom"
  "bat|optional|bat|default=bat"
  "eza|optional|eza|default=eza"
  "zoxide|optional|zoxide|default=zoxide"
)

readonly NPM_PACKAGES=(
  prettier
  eslint_d
  intelephense
  typescript-language-server
  "@tailwindcss/language-server"
  bash-language-server
  dockerfile-language-server-nodejs
  vscode-langservers-extracted
  pyright
  emmet-language-server
  live-server
  typescript
  neovim
)

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
    --dry-run) DRY_RUN=true ;;
    --verbose) VERBOSE=true ;;
    --yes | -y) ASSUME_YES=true ;;
    --check-only) CHECK_ONLY=true ;;
    --no-optional) NO_OPTIONAL=true ;;
    --skip-npm-global) SKIP_NPM_GLOBAL=true ;;
    --desktop)
      [[ "$PROFILE" == "portable" ]] && die "Options --desktop and --portable are mutually exclusive"
      PROFILE="desktop"
      ;;
    --portable)
      [[ "$PROFILE" == "desktop" ]] && die "Options --desktop and --portable are mutually exclusive"
      PROFILE="portable"
      ;;
    --help | -h)
      cat <<EOF
Usage: ${0##*/} [OPTIONS]

Options:
  --desktop           Configure desktop profile (full AI plugins enabled)
  --portable          Configure portable profile (disable AI/external plugins)
  --dry-run           Show what would be done without executing
  --verbose           Enable verbose output
  --yes, -y           Non-interactive: assume yes
  --check-only        Only verify installed dependencies, install nothing
  --no-optional       Skip optional packages (wl-clipboard, lazygit, ...)
  --skip-npm-global   Skip global npm package installation
  --help, -h          Show this help message

Log file: $LOG_FILE
EOF
      exit 0
      ;;
    *)
      log_error "Unknown option: $1 (see --help)"
      exit 2
      ;;
    esac
    shift
  done
}

# ---------------------------------------------------------------------------
# Command execution
# ---------------------------------------------------------------------------
command_exists() { command -v "$1" &>/dev/null; }

# Run a command with logging and dry-run support. Never uses eval: arguments
# are passed as an array so names like "@tailwindcss/language-server" are safe.
run_cmd() {
  local pretty
  printf -v pretty '%q ' "$@"
  pretty=${pretty% }
  if [[ "$VERBOSE" == true ]]; then
    log_info "Running: $pretty"
  fi
  echo "[$(date '+%F %T')] $pretty" >>"$LOG_FILE"
  if [[ "$DRY_RUN" == true ]]; then
    log_warn "[dry-run] $pretty"
    return 0
  fi
  if "$@" >>"$LOG_FILE" 2>&1; then
    return 0
  fi
  local rc=$?
  log_error "Command failed (exit $rc): $pretty"
  log_error "  details: $LOG_FILE"
  return $rc
}

# ---------------------------------------------------------------------------
# Distro detection (ID + ID_LIKE -> family)
# ---------------------------------------------------------------------------
detect_distro() {
  local os_release=/etc/os-release
  if [[ -r "$os_release" ]]; then
    # shellcheck disable=SC1090
    DISTRO_ID="$(. "$os_release" && echo "${ID:-unknown}" | tr '[:upper:]' '[:lower:]')"
    # shellcheck disable=SC1090
    DISTRO_ID_LIKE="$(. "$os_release" && echo "${ID_LIKE:-}" | tr '[:upper:]' '[:lower:]')"
    # shellcheck disable=SC1090
    DISTRO_PRETTY="$(. "$os_release" && echo "${PRETTY_NAME:-$DISTRO_ID}")"
  elif command_exists lsb_release; then
    DISTRO_ID="$(lsb_release -si | tr '[:upper:]' '[:lower:]')"
  elif [[ -f /etc/arch-release ]]; then
    DISTRO_ID="arch"
  elif [[ -f /etc/debian_version ]]; then
    DISTRO_ID="debian"
  elif [[ -f /etc/fedora-release ]]; then
    DISTRO_ID="fedora"
  fi
  DISTRO_FAMILY="$(resolve_family "$DISTRO_ID" "$DISTRO_ID_LIKE")"
}

# Map a distro ID (or, failing that, any ID_LIKE token) to a package family.
resolve_family() {
  local id="$1" id_like="$2" tok
  case "$id" in
  arch | manjaro | endeavouros | endeavouros-os | artix | cachyos | arcolinux | garuda | \
  hyperbola | parabola | rebornos | biglinux) echo "arch" ;;
  debian | ubuntu | pop | linuxmint | elementary | zorin | kali | raspbian | neon | devuan | \
  mx | mxlinux | parrot | deepin | trisquel | gnuinos) echo "debian" ;;
  fedora | rhel | centos | rocky | almalinux | nobara | ol | amzn | clear-linux-os) echo "rhel" ;;
  opensuse* | sles | suse | sled) echo "suse" ;;
  alpine) echo "alpine" ;;
  void) echo "void" ;;
  nixos) echo "nixos" ;;
  gentoo | pentoo) echo "gentoo" ;;
  *)
    for tok in $id_like; do
      case "$tok" in
      arch) echo "arch" && return 0 ;;
      debian | ubuntu) echo "debian" && return 0 ;;
      rhel | fedora | centos) echo "rhel" && return 0 ;;
      suse | opensuse) echo "suse" && return 0 ;;
      alpine) echo "alpine" && return 0 ;;
      void) echo "void" && return 0 ;;
      gentoo) echo "gentoo" && return 0 ;;
      esac
    done
    echo "unknown"
    ;;
  esac
}

package_manager() {
  case "$DISTRO_FAMILY" in
  arch) echo "pacman" ;;
  debian) echo "apt" ;;
  rhel) echo "dnf" ;;
  suse) echo "zypper" ;;
  alpine) echo "apk" ;;
  void) echo "xbps" ;;
  nixos) echo "nix" ;;
  gentoo) echo "emerge" ;;
  *) echo "" ;;
  esac
}

# ---------------------------------------------------------------------------
# Tool table helpers
# ---------------------------------------------------------------------------
# Print "name level cmd maps" for one tool.
tool_entry() {
  local want="$1" line
  for line in "${TOOLS_SPEC[@]}"; do
    [[ "${line%%|*}" == "$want" ]] && printf '%s\n' "$line" && return 0
  done
  return 1
}

tool_field() { # tool_field <tool> <field:name|level|cmd|maps>
  local entry rest
  entry="$(tool_entry "$1")" || return 1
  case "$2" in
  name) echo "${entry%%|*}" ;;
  level) rest="${entry#*|}"; echo "${rest%%|*}" ;;
  cmd) rest="${entry#*|}"; rest="${rest#*|}"; echo "${rest%%|*}" ;;
  maps) rest="${entry#*|}"; rest="${rest#*|}"; echo "${rest#*|}" ;;
  *) return 1 ;;
  esac
}

# Ordered package candidates for a tool on the current family. Family-specific
# names come first; the generic default is always the last candidate.
candidates_for() {
  local tool="$1" maps fam_map cands
  maps="$(tool_field "$tool" maps)" || return 1
  for fam_map in ${maps//,/ }; do
    if [[ "${fam_map%%=*}" == "$DISTRO_FAMILY" ]]; then
      fam_map="${fam_map#*=}"
      fam_map="${fam_map//+/ }"
      echo "$fam_map"
      break
    fi
  done
  for cands in ${maps//,/ }; do
    [[ "${cands%%=*}" == "default" ]] && echo "${cands#*=}"
  done
  return 0
}

# True when the tool's command is present, including distro-specific aliases
# (Debian ships fd as "fdfind" and bat as "batcat").
cmd_present() {
  local tool="$1" cmd="$2"
  case "$tool" in
  fd)
    command_exists fd || command_exists fdfind
    ;;
  bat)
    command_exists bat || command_exists batcat
    ;;
  venv)
    # On Debian/Ubuntu, python3 ships without ensurepip until python3-venv is installed.
    command_exists python3 && python3 -c "import venv, ensurepip" &>/dev/null
    ;;
  llvm)
    # Arch ships /usr/bin/llvm-config; Debian ships versioned llvm-config-N in PATH.
    command_exists llvm-config || compgen -c llvm-config- >/dev/null
    ;;
  *)
    command_exists "$cmd"
    ;;
  esac
}

# ---------------------------------------------------------------------------
# Package queries
# ---------------------------------------------------------------------------
# pkg_installed <pkg>: 0 installed, 1 not installed, 2 unknown distro.
pkg_installed() {
  local pkg="$1" out
  case "$DISTRO_FAMILY" in
  arch) pacman -Q "$pkg" &>/dev/null ;;
  debian) dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "^install ok installed$" ;;
  rhel | suse) rpm -q "$pkg" &>/dev/null ;;
  alpine) apk info -e "$pkg" &>/dev/null ;;
  void) xbps-query -l "$pkg" 2>/dev/null | grep -q "^ii" ;;
  nixos)
    out="$(nix-env -q 2>/dev/null)"
    grep -q "^${pkg}-" <<<"$out"
    ;;
  gentoo)
    out="$(equery list "$pkg" 2>/dev/null)"
    [[ -n "$out" && "$out" != *"( none )"* ]]
    ;;
  *) return 2 ;;
  esac
}

# pkg_available <pkg>: 0 available in repos, 1 not available, 2 unknown
# (repo query unsupported or indeterminate -> caller may optimistically try).
pkg_available() {
  local pkg="$1" out
  case "$DISTRO_FAMILY" in
  arch) pacman -Si "$pkg" &>/dev/null ;;
  debian) apt-cache show "$pkg" &>/dev/null ;;
  rhel)
    out="$(dnf -q list --available "$pkg" 2>/dev/null)"
    grep -qE "^${pkg//./\\.}\." <<<"$out"
    ;;
  suse)
    out="$(zypper --non-interactive search --match-words --type package "$pkg" 2>/dev/null)"
    grep -qE "^[[:space:]]*[i+|]?[[:space:]]*\|[[:space:]]*${pkg//./\\.}[[:space:]]*\|" <<<"$out"
    ;;
  alpine)
    out="$(apk search -e "$pkg" 2>/dev/null)"
    grep -qx "$pkg" <<<"$out"
    ;;
  void)
    out="$(xbps-query -Rs "$pkg" 2>/dev/null)"
    awk '{print $2}' <<<"$out" | sed 's/-[0-9][0-9._]*_[0-9].*$//' | grep -qx "$pkg"
    ;;
  nixos | gentoo) return 2 ;;
  *) return 2 ;;
  esac
}

# resolve_pkg <tool>: prints "<state> <pkg>" where state is "installed" or
# "available". Returns 1 when no candidate exists in this distro's repos.
resolve_pkg() {
  local tool="$1" cand st fallback=""
  local cands
  cands="$(candidates_for "$tool")"
  for cand in $cands; do
    if pkg_installed "$cand" 2>/dev/null; then
      echo "installed $cand"
      return 0
    fi
  done
  for cand in $cands; do
    pkg_available "$cand"
    st=$?
    if [[ $st -eq 0 ]]; then
      echo "available $cand"
      return 0
    elif [[ $st -eq 2 && -z "$fallback" ]]; then
      fallback="$cand"
    fi
  done
  if [[ -n "$fallback" ]]; then
    echo "available $fallback"
    return 0
  fi
  return 1
}

# ---------------------------------------------------------------------------
# Install steps
# ---------------------------------------------------------------------------
ensure_sudo() {
  [[ "$DRY_RUN" == true ]] && return 0
  [[ "${EUID:-$(id -u)}" -eq 0 ]] && return 0
  if ! command_exists sudo; then
    die "sudo is required to install system packages but is not installed. Run as root or install sudo."
  fi
  if [[ "$ASSUME_YES" == false && -t 0 ]]; then
    log_info "Requesting sudo credentials..."
    sudo -v || die "Could not obtain sudo credentials."
  fi
}

install_system_deps() {
  local pm
  pm="$(package_manager)"
  if [[ -z "$pm" ]]; then
    log_warn "Unsupported distribution: $DISTRO_ID (family: $DISTRO_FAMILY)."
    log_warn "Skipping system package installation; install these tools manually:"
    local t
    for t in "${TOOLS_SPEC[@]}"; do
      [[ "$(tool_field "${t%%|*}" level)" == "check" ]] && continue
      cmd_present "${t%%|*}" "$(tool_field "${t%%|*}" cmd)" || printf '  %s\n' "${t%%|*}"
    done
    return 0
  fi

  log_info "Detected: $DISTRO_PRETTY (family: $DISTRO_FAMILY, package manager: $pm)"

  local tool level cmd t
  local -a to_install=()
  local -a missing_after=()

  for t in "${TOOLS_SPEC[@]}"; do
    tool="${t%%|*}"
    level="$(tool_field "$tool" level)"
    cmd="$(tool_field "$tool" cmd)"
    [[ "$level" == "check" ]] && continue
    [[ "$NO_OPTIONAL" == true && "$level" == "optional" ]] && continue

    if cmd_present "$tool" "$cmd"; then
      log_success "Already present: $tool ($cmd)"
      continue
    fi

    local state pkg
    if state="$(resolve_pkg "$tool")"; then
      pkg="${state#* }"
      if [[ "$state" == installed\ * ]]; then
        log_warn "$tool: package $pkg is installed but '$cmd' is not in PATH (restart shell or fix PATH)"
        continue
      fi
      to_install+=("$pkg")
      log_info "Will install: $pkg (for $tool)"
    else
      log_warn "No package found for '$tool' on $DISTRO_FAMILY. Candidates tried: $(candidates_for "$tool" | tr '\n' ' ')"
      [[ "$level" == "optional" ]] || missing_after+=("$tool")
    fi
  done

  if [[ ${#to_install[@]} -gt 0 ]]; then
    ensure_sudo
    # Refresh metadata once; a failure here is not fatal (lists may be current).
    case "$DISTRO_FAMILY" in
    debian)
      run_cmd sudo apt-get update -qq || log_warn "apt-get update failed; continuing with cached lists"
      ;;
    void)
      run_cmd sudo xbps-install -S -y || log_warn "xbps index refresh failed; continuing"
      ;;
    esac
    install_packages "${to_install[@]}"
  else
    log_success "No system packages pending installation"
  fi

  # Debian/Ubuntu name their binaries differently; bridge the gap once tools exist.
  if [[ "$DISTRO_FAMILY" == "debian" ]]; then
    if command_exists fdfind && ! command_exists fd; then
      run_cmd sudo ln -sf "$(command -v fdfind)" /usr/local/bin/fd
    fi
    if command_exists batcat && ! command_exists bat; then
      run_cmd sudo ln -sf "$(command -v batcat)" /usr/local/bin/bat
    fi
  fi

  # Re-check required tools that were not resolvable/installed.
  for tool in ${missing_after[@]+"${missing_after[@]}"}; do
    cmd="$(tool_field "$tool" cmd)"
    cmd_present "$tool" "$cmd" || log_warn "Required tool still missing: $tool"
  done
}

# Install a package list with one transaction per package manager; on failure,
# retry each package individually so a single bad name never blocks the rest.
install_packages() {
  local -a pkgs=("$@")
  local -a cmd
  case "$DISTRO_FAMILY" in
  arch) cmd=(sudo pacman -Syu --needed --noconfirm --) ;;
  debian) cmd=(sudo apt-get install -y --) ;;
  rhel) cmd=(sudo dnf install -y --) ;;
  suse) cmd=(sudo zypper --non-interactive install -y --) ;;
  alpine) cmd=(sudo apk add --) ;;
  void) cmd=(sudo xbps-install -y --) ;;
  nixos | gentoo) cmd=("") ;; # handled per package below
  *) cmd=("") ;;
  esac

  if [[ -n "${cmd[0]}" ]]; then
    if run_cmd "${cmd[@]}" "${pkgs[@]}"; then
      log_success "Installed: ${pkgs[*]}"
      return 0
    fi
    log_warn "Batch install failed; retrying packages one by one to isolate bad names"
    local pkg
    for pkg in "${pkgs[@]}"; do
      if run_cmd "${cmd[@]}" "$pkg"; then
        log_success "Installed: $pkg"
      else
        log_warn "Could not install: $pkg (continuing)"
      fi
    done
    return 0
  fi

  local pkg
  for pkg in "${pkgs[@]}"; do
    case "$DISTRO_FAMILY" in
    nixos)
      run_cmd nix-env -iA "nixpkgs.$pkg" || log_warn "Failed: nix-env -iA nixpkgs.$pkg (use configuration.nix instead)"
      ;;
    gentoo)
      run_cmd sudo emerge --ask=n "$pkg" || log_warn "Failed: emerge $pkg"
      ;;
    esac
  done
}

install_node() {
  if command_exists node && command_exists npm; then
    log_success "Node.js ($(node --version 2>/dev/null)) and npm ($(npm --version 2>/dev/null)) already installed"
    return 0
  fi
  log_info "Installing Node.js and npm..."
  ensure_sudo
  case "$DISTRO_FAMILY" in
  arch)
    run_cmd sudo pacman -S --needed --noconfirm -- nodejs npm
    ;;
  debian)
    if ! command_exists node; then
      run_cmd curl -fsSL https://deb.nodesource.com/setup_lts.x -o /tmp/nodesource_setup.sh &&
        run_cmd sudo -E bash /tmp/nodesource_setup.sh &&
        rm -f /tmp/nodesource_setup.sh
    fi
    run_cmd sudo apt-get install -y nodejs
    ;;
  rhel)
    run_cmd sudo dnf install -y nodejs ||
      log_warn "dnf nodejs failed; try: sudo dnf module install -y nodejs:20/common"
    ;;
  suse)
    run_cmd sudo zypper --non-interactive install -y nodejs npm
    ;;
  alpine)
    run_cmd sudo apk add nodejs npm
    ;;
  void)
    run_cmd sudo xbps-install -y nodejs npm
    ;;
  nixos)
    run_cmd nix-env -iA nixpkgs.nodejs
    ;;
  gentoo)
    run_cmd sudo emerge --ask=n net-libs/nodejs
    ;;
  *)
    log_warn "Unsupported distribution for Node.js: $DISTRO_ID. Install Node.js >= 18 manually."
    return 0
    ;;
  esac

  if command_exists node && command_exists npm; then
    log_success "Node.js ($(node --version)) and npm ($(npm --version)) installed"
  else
    log_warn "Node.js/npm installation did not complete; global npm packages will be skipped"
  fi
}

npm_global_installed() {
  local pkg="$1"
  [[ -n "$NPM_ROOT_G" && -d "$NPM_ROOT_G/$pkg" ]]
}

install_npm_globals() {
  if [[ "$SKIP_NPM_GLOBAL" == true ]]; then
    log_warn "Skipping global npm packages (--skip-npm-global)"
    return 0
  fi
  if ! command_exists npm; then
    log_warn "npm not available; skipping global npm packages"
    return 0
  fi

  NPM_ROOT_G="$(npm root -g 2>/dev/null || true)"
  if [[ -z "$NPM_ROOT_G" ]]; then
    log_warn "Could not resolve npm global root; skipping global npm packages"
    return 0
  fi
  log_info "Global npm packages (prefix: $NPM_ROOT_G)"

  local -a npm_cmd=(npm install -g --)
  local prefix
  prefix="$(npm config get prefix 2>/dev/null || echo /usr/local)"
  if [[ ! -w "$prefix" && "$prefix" != "$HOME"* && "${EUID:-$(id -u)}" -ne 0 && "$DRY_RUN" == false ]]; then
    log_warn "npm prefix ($prefix) is not writable; using sudo"
    ensure_sudo
    npm_cmd=(sudo npm install -g --)
  fi

  local pkg
  local -a missing=()
  for pkg in "${NPM_PACKAGES[@]}"; do
    if npm_global_installed "$pkg"; then
      log_success "Already installed: $pkg"
    else
      missing+=("$pkg")
    fi
  done
  if [[ ${#missing[@]} -eq 0 ]]; then
    log_success "All global npm packages are already installed"
    return 0
  fi

  for pkg in "${missing[@]}"; do
    if run_cmd "${npm_cmd[@]}" "$pkg"; then
      log_success "Installed: $pkg"
    else
      log_warn "Failed to install npm package: $pkg (continuing)"
    fi
  done
}

# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------
verify_installations() {
  log_info "Verifying installations..."
  local failed_required=0
  local tool level cmd t pkg

  for t in "${TOOLS_SPEC[@]}"; do
    tool="${t%%|*}"
    level="$(tool_field "$tool" level)"
    cmd="$(tool_field "$tool" cmd)"
    if cmd_present "$tool" "$cmd"; then
      log_success "Found: $cmd"
    elif [[ "$level" == "optional" ]]; then
      log_warn "Missing (optional): $tool"
    else
      log_error "Missing (required): $tool (command: $cmd)"
      failed_required=1
    fi
  done

  if command_exists npm; then
    NPM_ROOT_G="${NPM_ROOT_G:-$(npm root -g 2>/dev/null || true)}"
    local pkg
    for pkg in "${NPM_PACKAGES[@]}"; do
      if npm_global_installed "$pkg"; then
        log_success "npm global: $pkg"
      else
        log_warn "npm global missing: $pkg"
      fi
    done
  fi

  if [[ $failed_required -ne 0 ]]; then
    log_error "Some required tools are missing. See log: $LOG_FILE"
    return 1
  fi
  log_success "All required tools verified successfully"
  return 0
}

# ---------------------------------------------------------------------------
# Shell config detection
# ---------------------------------------------------------------------------
detect_shell_config() {
  local shell_name
  shell_name="$(basename "${SHELL:-/bin/bash}")"
  case "$shell_name" in
  bash) echo "~/.bashrc" ;;
  zsh) echo "~/.zshrc" ;;
  fish) echo "~/.config/fish/config.fish" ;;
  *) echo "~/.profile" ;;
  esac
}


# ---------------------------------------------------------------------------
# Profile selection (desktop vs portable)
# ---------------------------------------------------------------------------
select_profile() {
  if [[ -n "$PROFILE" ]]; then
    log_info "Profile selected via CLI: $PROFILE"
    return 0
  fi

  if [[ -t 0 && "$ASSUME_YES" == false ]]; then
    echo
    log_info "Select Neovim profile:"
    echo "  1) Desktop  - Full AI plugins enabled (codecompanion, img-clip, fidget)"
    echo "  2) Portable - No AI or external-connection plugins"
    local choice=""
    while true; do
      if ! read -r -p "Choose profile [1/2] (default: 1): " choice; then
        choice="1"
      fi
      case "${choice:-1}" in
      1 | desktop | Desktop | DESKTOP)
        PROFILE="desktop"
        break
        ;;
      2 | portable | Portable | PORTABLE)
        PROFILE="portable"
        break
        ;;
      *)
        log_warn "Invalid selection: '$choice'. Please enter 1 or 2."
        ;;
      esac
    done
    log_info "Profile selected interactively: $PROFILE"
  else
    if [[ -f /.dockerenv ]]; then
      PROFILE="portable"
      log_info "Non-interactive session inside container (/.dockerenv detected): selecting portable profile"
    else
      PROFILE="desktop"
      log_info "Non-interactive session: selecting desktop profile"
    fi
  fi
}

apply_profile() {
  local marker="$NVIM_CONFIG_DIR/.portable"

  if [[ "$PROFILE" == "portable" ]]; then
    log_info "Applying portable profile (AI/external plugins disabled)..."
    if [[ ! -d "$NVIM_CONFIG_DIR" ]]; then
      run_cmd mkdir -p "$NVIM_CONFIG_DIR" || die "Failed to create Neovim config directory: $NVIM_CONFIG_DIR"
    fi
    run_cmd touch "$marker" || die "Failed to create profile marker: $marker"
    if [[ "$DRY_RUN" == true ]]; then
      log_info "Portable marker would be created at: $marker"
    else
      log_success "Portable profile enabled ($marker)"
    fi
  else
    log_info "Applying desktop profile (full AI plugins enabled)..."
    if [[ -e "$marker" ]]; then
      run_cmd rm -f "$marker" || die "Failed to remove profile marker: $marker"
      if [[ "$DRY_RUN" == true ]]; then
        log_info "Portable marker would be removed from: $marker"
      else
        log_success "Desktop profile enabled (removed $marker)"
      fi
    else
      log_success "Desktop profile enabled (no $marker marker present)"
    fi
  fi
}

# ---------------------------------------------------------------------------
# Summary / main
# ---------------------------------------------------------------------------
print_summary() {
  local profile_display="${PROFILE:-desktop}"
  local marker="$NVIM_CONFIG_DIR/.portable"
  echo
  log_info "========================================="
  log_info "  Neovim Dependencies Setup Complete"
  log_info "========================================="
  echo
  if [[ "$profile_display" == "portable" ]]; then
    log_info "Profile:  portable (AI/external plugins disabled; marker: $marker)"
  else
    log_info "Profile:  desktop (full AI plugins enabled)"
  fi
  log_info "Log file: $LOG_FILE"
  echo
  log_info "Next steps:"
  log_info "  1. Restart your shell or run: source $(detect_shell_config)"
  log_info "  2. Open Neovim: nvim"
  log_info "  3. Let Mason and Lazy.nvim install remaining plugins"
  echo
  log_info "Useful commands:"
  log_info "  :Mason          - Manage LSP servers, linters, formatters"
  log_info "  :Lazy           - Manage plugins"
  log_info "  :checkhealth    - Verify Neovim health"
  echo
}

main() {
  parse_args "$@"

  log_info "Starting Neovim dependencies setup..."
  log_info "Log file: $LOG_FILE"
  [[ "$DRY_RUN" == true ]] && log_warn "DRY RUN MODE - no changes will be made"

  detect_distro

  if [[ "$CHECK_ONLY" == true ]]; then
    verify_installations
    exit $?
  fi

  select_profile
  apply_profile

  install_system_deps
  install_node
  install_npm_globals

  if ! verify_installations; then
    log_error "Verification failed. Some tools may be missing."
    log_error "Check the log file: $LOG_FILE"
    exit 1
  fi

  print_summary
  log_success "Setup completed successfully!"
}

trap 'log_error "Interrupted"; exit 130' INT TERM

# Run main only when executed directly (allows sourcing for tests).
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
