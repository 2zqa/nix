default: sudo
    git add derivations/ modules/ configuration.nix
    nixos-rebuild --sudo --flake ~/nix#lonepine switch

update: sudo celeste
    nix flake update
    nixos-rebuild --sudo --flake ~/nix#lonepine switch

upgrade: update

sudo:
    sudo -v

gc: sudo
    sudo nix-collect-garbage --delete-older-than 1d

celeste:
    nix-store --add-fixed sha256 ~/Documenten/celeste-linux.zip

dry-build:
    nixos-rebuild --sudo dry-build --flake ~/nix#lonepine
