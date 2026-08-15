#!/bin/bash
set -euo pipefail

# Colors for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

# Logging functions
log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Configuration
DRY_RUN=false
VERBOSE=false
SKIP_NPM_GLOBAL=false
SKIP_NVIDIA_KEY=false
LOG_FILE="/tmp/nvim-setup-$(date +%Y%m%d-%H%M%S).log"

# Parse command line arguments
parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
    --dry-run) DRY_RUN=true ;;
    --verbose) VERBOSE=true ;;
    --skip-npm-global) SKIP_NPM_GLOBAL=true ;;
    --skip-nvidia-key) SKIP_NVIDIA_KEY=true ;;
    --help)
      cat <<EOF
Usage: $0 [OPTIONS]

Options:
  --dry-run           Show what would be done without executing
  --verbose           Enable verbose output
  --skip-npm-global   Skip global npm package installation
  --skip-nvidia-key   Skip NVIDIA_API_KEY configuration
  --help              Show this help message

EOF
      exit 0
      ;;
    *)
      log_error "Unknown option: $1"
      exit 1
      ;;
    esac
    shift
  done
}

# Execute command with logging and dry-run support
run_cmd() {
  local cmd="$*"
  if [[ "$VERBOSE" == true ]]; then
    log_info "Running: $cmd"
  fi
  echo "[$(date '+%H:%M:%S')] $cmd" >>"$LOG_FILE"
  if [[ "$DRY_RUN" == true ]]; then
    log_warn "[DRY-RUN] Would execute: $cmd"
    return 0
  fi
  if eval "$cmd" >>"$LOG_FILE" 2>&1; then
    return 0
  else
    local exit_code=$?
    log_error "Command failed (exit code $exit_code): $cmd"
    log_error "Check log file: $LOG_FILE"
    return $exit_code
  fi
}

# Check if a command exists
command_exists() {
  command -v "$1" &>/dev/null
}

# Check if a package is installed (distro-agnostic)
package_installed() {
  local pkg="$1"
  local distro
  distro=$(detect_distro)
  case "$distro" in
  arch | manjaro | endeavouros | artix)
    pacman -Q "$pkg" &>/dev/null
    ;;
  debian | ubuntu | pop | linuxmint | elementary | zorin | kali | kali-linux)
    dpkg -l "$pkg" 2>/dev/null | grep -q "^ii"
    ;;
  fedora | rhel | centos)
    rpm -q "$pkg" &>/dev/null
    ;;
  opensuse* | suse)
    rpm -q "$pkg" &>/dev/null
    ;;
  alpine)
    apk info -e "$pkg" &>/dev/null
    ;;
  void)
    xbps-query -l "$pkg" &>/dev/null
    ;;
  nixos)
    nix-env -q | grep -q "^$pkg-"
    ;;
  gentoo)
    equery list "$pkg" &>/dev/null
    ;;
  *)
    return 1
    ;;
  esac
}

# Detect Linux distribution
detect_distro() {
  if [[ -f /etc/os-release ]]; then
    # shellcheck source=/dev/null
    . /etc/os-release
    echo "${ID,,}"
  elif command_exists lsb_release; then
    lsb_release -si | tr '[:upper:]' '[:lower:]'
  elif [[ -f /etc/arch-release ]]; then
    echo "arch"
  elif [[ -f /etc/debian_version ]]; then
    echo "debian"
  elif [[ -f /etc/fedora-release ]]; then
    echo "fedora"
  else
    echo "unknown"
  fi
}

# Get package name for a given tool based on distro
get_pkg_name() {
  local tool="$1"
  local distro
  distro=$(detect_distro)

  case "$tool" in
  fd)
    case "$distro" in
    debian | ubuntu | pop | linuxmint | elementary | zorin | kali | kali-linux) echo "fd-find" ;;
    *) echo "fd" ;;
    esac
    ;;
  wl-clipboard)
    case "$distro" in
    alpine) echo "wl-clipboard" ;;
    nixos) echo "wl-clipboard" ;;
    *) echo "wl-clipboard" ;;
    esac
    ;;
  tree-sitter-cli)
    case "$distro" in
    debian | ubuntu | pop | linuxmint | elementary | zorin | kali | kali-linux) echo "tree-sitter-cli" ;;
    arch | manjaro | endeavouros | artix) echo "tree-sitter-cli" ;;
    fedora | rhel | centos) echo "tree-sitter-cli" ;;
    *) echo "tree-sitter-cli" ;;
    esac
    ;;
  python3-pip)
    case "$distro" in
    arch | manjaro | endeavouros | artix) echo "python-pip" ;;
    *) echo "python3-pip" ;;
    esac
    ;;
  python3-venv)
    case "$distro" in
    arch | manjaro | endeavouros | artix) echo "python" ;;
    *) echo "python3-venv" ;;
    esac
    ;;
  php-cli)
    case "$distro" in
    arch | manjaro | endeavouros | artix) echo "php" ;;
    nixos) echo "php" ;;
    gentoo) echo "dev-lang/php" ;;
    alpine) echo "php83-cli" ;;
    *) echo "php-cli" ;;
    esac
    ;;
  cargo)
    case "$distro" in
    arch | manjaro | endeavouros | artix) echo "rust" ;;
    *) echo "cargo" ;;
    esac
    ;;
  rustc)
    case "$distro" in
    arch | manjaro | endeavouros | artix) echo "rust" ;;
    *) echo "rustc" ;;
    esac
    ;;
  *)
    echo "$tool"
    ;;
  esac
}

# Install system dependencies for the detected distro
install_system_deps() {
  local distro
  distro=$(detect_distro)
  log_info "Installing system dependencies for $distro..."

  # Base packages needed for Neovim + Mason + LSPs
  local base_packages=(
    git
    gcc
    make
    unzip
    curl
    ripgrep
    fd
    python3
    python3-pip
    python3-venv
    go
    php
    php-cli
    composer
    cargo
    rustc
    clang
    llvm
    tree-sitter-cli
  )

  # Optional packages (may not be available on all distros)
  local optional_packages=(
    wl-clipboard
    lazygit
    fzf
    bottom
    bat
    eza
    zoxide
  )

  local all_packages=()
  for pkg in "${base_packages[@]}"; do
    all_packages+=("$(get_pkg_name "$pkg")")
  done
  for pkg in "${optional_packages[@]}"; do
    all_packages+=("$(get_pkg_name "$pkg")")
  done

  # Filter out duplicates and empty entries
  local unique_packages=()
  local seen=()
  for pkg in "${all_packages[@]}"; do
    [[ -n "$pkg" && ! " ${seen[*]} " =~ " ${pkg} " ]] && unique_packages+=("$pkg") && seen+=("$pkg")
  done

  # Check which packages are already installed
    # First check if the command/binary exists (covers npm, manual installs, etc.)
    # Then fall back to package manager check
  local missing_packages=()
  local installed_packages=()
  for pkg in "${unique_packages[@]}"; do
      # Map package name to command name for detection
      local cmd_name="$pkg"
      case "$pkg" in
        tree-sitter-cli) cmd_name="tree-sitter" ;;
        python3-pip|python-pip) cmd_name="pip3" ;;
        python3-venv|python) cmd_name="python3" ;;
        php-cli|php) cmd_name="php" ;;
        cargo|rust) cmd_name="cargo" ;;
        rustc|rust) cmd_name="rustc" ;;
        nodejs|nodejs-lts) cmd_name="node" ;;
        npm|nodejs-npm) cmd_name="npm" ;;
        ripgrep) cmd_name="rg" ;;
        fd-find|fd) cmd_name="fd" ;;
        wl-clipboard) cmd_name="wl-copy" ;;
        bottom) cmd_name="btm" ;;
        lazygit) cmd_name="lazygit" ;;
        fzf) cmd_name="fzf" ;;
        bat) cmd_name="bat" ;;
        eza) cmd_name="eza" ;;
        zoxide) cmd_name="zoxide" ;;
      esac
  
      if command_exists "$cmd_name" || package_installed "$pkg"; then
      installed_packages+=("$pkg")
        log_success "Already installed: $pkg (command: $cmd_name)"
    else
      missing_packages+=("$pkg")
    fi
  done

  if [[ ${#missing_packages[@]} -eq 0 ]]; then
    log_success "All system packages are already installed!"
    return 0
  fi

  log_info "Packages to install: ${missing_packages[*]}"
  if [[ ${#installed_packages[@]} -gt 0 ]]; then
    log_info "Already installed (skipped): ${installed_packages[*]}"
  fi

  case "$distro" in
  arch | manjaro | endeavouros | artix)
    run_cmd "sudo pacman -Syu --noconfirm --needed ${missing_packages[*]}"
    ;;
  debian | ubuntu | pop | linuxmint | elementary | zorin | kali | kali-linux)
    run_cmd "sudo apt update && sudo apt install -y ${missing_packages[*]}"
    # Create symlink for fd-find -> fd on debian/ubuntu
    if command_exists fdfind && ! command_exists fd; then
      run_cmd "sudo ln -sf $(command -v fdfind) /usr/local/bin/fd"
    fi
    ;;
  fedora | rhel | centos)
    run_cmd "sudo dnf install -y ${missing_packages[*]}"
    ;;
  opensuse* | suse)
    run_cmd "sudo zypper install -y ${missing_packages[*]}"
    ;;
  alpine)
    run_cmd "sudo apk add ${missing_packages[*]}"
    ;;
  void)
    run_cmd "sudo xbps-install -Sy ${missing_packages[*]}"
    ;;
  nixos)
    # NixOS uses nix-env or configuration.nix; we'll try nix-env for user packages
    for pkg in "${missing_packages[@]}"; do
      run_cmd "nix-env -iA nixpkgs.$pkg" || log_warn "Failed to install $pkg via nix-env (may need configuration.nix)"
    done
    ;;
  gentoo)
    for pkg in "${missing_packages[@]}"; do
      run_cmd "sudo emerge --ask=n $pkg" || log_warn "Failed to emerge $pkg"
    done
    ;;
  *)
    log_error "Unsupported distribution: $distro"
    log_error "Please install dependencies manually:"
    printf '  %s\n' "${missing_packages[@]}"
    exit 1
    ;;
  esac

  log_success "System dependencies installation completed"
}

# Install Node.js and npm
install_npm() {
  local distro
  distro=$(detect_distro)
  log_info "Installing Node.js and npm for $distro..."

  if command_exists node && command_exists npm; then
    log_success "Node.js ($(node --version)) and npm ($(npm --version)) already installed"
    return 0
  fi

  case "$distro" in
  arch | manjaro | endeavouros | artix)
    run_cmd "sudo pacman -S --noconfirm --needed nodejs npm"
    ;;
  debian | ubuntu | pop | linuxmint | elementary | zorin | kali | kali-linux)
    # Use NodeSource repository for newer Node.js versions
    if ! command_exists node; then
      run_cmd "curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -"
    fi
    run_cmd "sudo apt install -y nodejs"
    ;;
  fedora | rhel | centos)
    run_cmd "sudo dnf module install -y nodejs:20/common"
    ;;
  opensuse* | suse)
    run_cmd "sudo zypper install -y nodejs20 npm20"
    ;;
  alpine)
    run_cmd "sudo apk add nodejs npm"
    ;;
  void)
    run_cmd "sudo xbps-install -S nodejs npm"
    ;;
  nixos)
    run_cmd "nix-env -iA nixpkgs.nodejs_lts"
    ;;
  gentoo)
    run_cmd "sudo emerge --ask=n net-libs/nodejs"
    ;;
  *)
    log_error "Unsupported distribution for Node.js installation: $distro"
    exit 1
    ;;
  esac

  # Verify installation
  if command_exists node && command_exists npm; then
    log_success "Node.js ($(node --version)) and npm ($(npm --version)) installed successfully"
  else
    log_error "Node.js/npm installation failed"
    exit 1
  fi
}

# Install global npm packages
install_npm_globals() {
  if [[ "$SKIP_NPM_GLOBAL" == true ]]; then
    log_warn "Skipping global npm package installation (--skip-npm-global)"
    return 0
  fi

  log_info "Installing global npm packages..."

  local npm_packages=(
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
    tree-sitter-cli
    typescript
    neovim
    "@vtsls/language-server"
    "@vue/language-server"
    "yaml-language-server"
    "dockerfile-language-server-nodejs"
  )

  # Check if npm prefix is writable without sudo
  local npm_prefix
  npm_prefix=$(npm config get prefix 2>/dev/null || echo "/usr/local")
  local use_sudo=false

  if [[ ! -w "$npm_prefix" && "$npm_prefix" != "$HOME"* ]]; then
    use_sudo=true
    log_warn "npm prefix ($npm_prefix) not writable, using sudo"
  fi

  local npm_cmd="npm install -g"
  [[ "$use_sudo" == true ]] && npm_cmd="sudo $npm_cmd"

  local missing_npm_packages=()
  local installed_npm_packages=()

  for pkg in "${npm_packages[@]}"; do
    if npm list -g "$pkg" &>/dev/null; then
      installed_npm_packages+=("$pkg")
      log_success "Already installed: $pkg"
    else
      missing_npm_packages+=("$pkg")
    fi
  done

  if [[ ${#missing_npm_packages[@]} -eq 0 ]]; then
    log_success "All global npm packages are already installed!"
    return 0
  fi

  log_info "npm packages to install: ${missing_npm_packages[*]}"
  if [[ ${#installed_npm_packages[@]} -gt 0 ]]; then
    log_info "Already installed (skipped): ${installed_npm_packages[*]}"
  fi

  for pkg in "${missing_npm_packages[@]}"; do
    log_info "Installing npm package: $pkg"
    if run_cmd "$npm_cmd $pkg"; then
      log_success "Installed: $pkg"
    else
      log_warn "Failed to install: $pkg (continuing...)"
    fi
  done

  log_success "Global npm packages installation completed"
}

# Detect shell configuration file
detect_shell_config() {
  local shell_name
  shell_name=$(basename "$SHELL")
  case "$shell_name" in
  bash) echo "~/.bashrc" ;;
  zsh) echo "~/.zshrc" ;;
  fish) echo "~/.config/fish/config.fish" ;;
  *) echo "~/.profile" ;;
  esac
}

# Setup NVIDIA_API_KEY in shell configuration
setup_nvidia_api_key() {
  if [[ "$SKIP_NVIDIA_KEY" == true ]]; then
    log_warn "Skipping NVIDIA_API_KEY configuration (--skip-nvidia-key)"
    return 0
  fi

  local config_file
  config_file=$(detect_shell_config)
  local config_path="${config_file/#\~/$HOME}"

  log_info "Configuring NVIDIA_API_KEY"
  log_info "Shell: $(basename "$SHELL")"
  log_info "Config file: $config_file"

  # Check if already in environment
  if [[ -n "${NVIDIA_API_KEY:-}" ]]; then
    log_success "NVIDIA_API_KEY already set in current session"
    return 0
  fi

  # Check if already in config file
  if [[ -f "$config_path" ]] && grep -q "NVIDIA_API_KEY" "$config_path" 2>/dev/null; then
    log_success "NVIDIA_API_KEY already configured in $config_file"
    # shellcheck source=/dev/null
    source "$config_path" 2>/dev/null || true
    return 0
  fi

  echo
  log_info "Please enter your NVIDIA_API_KEY (or press Enter to skip):"
  read -r -p "  API Key: " nvidia_key

  if [[ -z "$nvidia_key" ]]; then
    log_warn "No API key provided. You can configure it later manually."
    return 0
  fi

  mkdir -p "$(dirname "$config_path")"

  case "$(basename "$SHELL")" in
  fish)
    {
      echo ""
      echo "# NVIDIA_API_KEY for AI agent"
      echo "set -x NVIDIA_API_KEY \"$nvidia_key\""
    } >>"$config_path"
    ;;
  *)
    {
      echo ""
      echo "# NVIDIA_API_KEY for AI agent"
      echo "export NVIDIA_API_KEY=\"$nvidia_key\""
    } >>"$config_path"
    ;;
  esac

  log_success "NVIDIA_API_KEY added to $config_file"
  export NVIDIA_API_KEY="$nvidia_key"
  log_success "NVIDIA_API_KEY loaded in current session"
}

# Verify installations
verify_installations() {
  log_info "Verifying installations..."

  local required_commands=(
    "git"
    "gcc"
    "make"
    "unzip"
    "curl"
    "rg"
    "fd"
    "python3"
    "pip3"
    "go"
    "php"
    "composer"
    "cargo"
    "rustc"
    "clang"
    "node"
    "npm"
    "nvim"
  )

  local optional_commands=(
    "lazygit"
    "fzf"
    "btm"
    "bat"
    "eza"
    "zoxide"
    "wl-copy"
  )

  local missing_required=()
  local missing_optional=()

  for cmd in "${required_commands[@]}"; do
    if command_exists "$cmd"; then
      log_success "Found: $cmd"
    else
      missing_required+=("$cmd")
      log_error "Missing (required): $cmd"
    fi
  done

  for cmd in "${optional_commands[@]}"; do
    if command_exists "$cmd"; then
      log_success "Found: $cmd"
    else
      missing_optional+=("$cmd")
      log_warn "Missing (optional): $cmd"
    fi
  done

  # Verify npm global packages
  local npm_globals=(
    "prettier"
    "eslint_d"
    "typescript-language-server"
    "pyright"
    "tree-sitter-cli"
  )

  for pkg in "${npm_globals[@]}"; do
    if npm list -g "$pkg" &>/dev/null; then
      log_success "npm global: $pkg"
    else
      log_warn "npm global missing: $pkg"
    fi
  done

  if [[ ${#missing_required[@]} -gt 0 ]]; then
    log_error "Some required tools are missing. Check the log for details."
    return 1
  fi

  log_success "All required tools verified successfully!"
  return 0
}

# Print summary
print_summary() {
  echo
  log_info "========================================="
  log_info "  Neovim Dependencies Setup Complete"
  log_info "========================================="
  echo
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

# Main function
main() {
  parse_args "$@"

  log_info "Starting Neovim dependencies setup..."
  log_info "Log file: $LOG_FILE"
  [[ "$DRY_RUN" == true ]] && log_warn "DRY RUN MODE - No changes will be made"

  install_system_deps
  install_npm
  install_npm_globals

  if ! verify_installations; then
    log_error "Verification failed. Some tools may be missing."
    log_error "Check the log file: $LOG_FILE"
    exit 1
  fi

  setup_nvidia_api_key
  print_summary

  log_success "Setup completed successfully!"
}

# Run main if script is executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
