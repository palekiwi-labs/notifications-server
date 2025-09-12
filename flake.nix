{
  description = "A Rust flake with fenix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, fenix, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      rustToolchain = fenix.packages.${system}.stable.toolchain;
    in
    {
      packages.${system}.default = pkgs.rustPlatform.buildRustPackage {
        pname = "notifications-server";
        version = "0.1.0";
        
        src = ./.;
        
        cargoHash = "sha256-n/wvVnr32LFuOTowXrPbvViI5us5zf5/tVrVU14YS6w=";
        
        nativeBuildInputs = [
          pkgs.pkg-config
        ];
        
        buildInputs = [
          pkgs.openssl
        ];
        
        PKG_CONFIG_PATH = "${pkgs.openssl.dev}/lib/pkgconfig";
        OPENSSL_DIR = pkgs.openssl.dev;
        OPENSSL_LIB_DIR = "${pkgs.openssl.out}/lib";
        OPENSSL_INCLUDE_DIR = "${pkgs.openssl.dev}/include";
      };

      devShells.${system}.default = pkgs.mkShell
        {
          buildInputs = [
            rustToolchain
            pkgs.rust-analyzer
            pkgs.cargo-expand
            pkgs.cargo-watch
            pkgs.cargo-edit
            pkgs.openssl
            pkgs.pkg-config

          ];

          shellHook = ''
            export PKG_CONFIG_PATH="${pkgs.openssl.dev}/lib/pkgconfig:$PKG_CONFIG_PATH"
            export OPENSSL_DIR="${pkgs.openssl.dev}"
            export OPENSSL_LIB_DIR="${pkgs.openssl.out}/lib"
            export OPENSSL_INCLUDE_DIR="${pkgs.openssl.dev}/include"
            echo "Rust development environment ready!"
            echo "Rust version: $(rustc --version)"
            echo "OpenSSL version: $(openssl version)"
          '';
        };
    };
}
