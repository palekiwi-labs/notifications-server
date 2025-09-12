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
      forAllSystems = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      pkgsFor = system: nixpkgs.legacyPackages.${system};
      rustToolchainFor = system: fenix.packages.${system}.stable.toolchain;
      
      buildPackage = system: 
        let
          pkgs = pkgsFor system;
        in
        pkgs.rustPlatform.buildRustPackage {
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
    in
    {
      packages = forAllSystems (system: {
        default = buildPackage system;
        notifications-server = buildPackage system;
      });

      devShells = forAllSystems (system: 
        let
          pkgs = pkgsFor system;
          rustToolchain = rustToolchainFor system;
        in
        {
          default = pkgs.mkShell {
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
        }
      );

      nixosModules.default = { config, lib, pkgs, ... }: 
        let
          cfg = config.services.notifications-server;
          pkg = buildPackage pkgs.system;
        in
        {
          options.services.notifications-server = {
            enable = lib.mkEnableOption "notifications server";
            
            port = lib.mkOption {
              type = lib.types.port;
              default = 3000;
              description = lib.mdDoc "Port to listen on";
            };
            
            hostname = lib.mkOption {
              type = lib.types.str;
              default = "localhost";
              description = lib.mdDoc "Hostname to bind to";
            };
            
            notifyCommand = lib.mkOption {
              type = lib.types.str;
              description = lib.mdDoc "Command to execute for notifications";
              example = "notify-send \"$NOTIFY_TITLE\" \"$NOTIFY_MESSAGE\"";
            };
            
            gotifyHost = lib.mkOption {
              type = lib.types.str;
              default = "localhost:8780";
              description = lib.mdDoc "Gotify server host";
            };
            
            gotifyTokenFile = lib.mkOption {
              type = lib.types.path;
              description = lib.mdDoc "Path to file containing Gotify token";
            };
            
            user = lib.mkOption {
              type = lib.types.str;
              default = "notifications-server";
              description = lib.mdDoc "User to run the service as";
            };
            
            group = lib.mkOption {
              type = lib.types.str;
              default = "notifications-server";
              description = lib.mdDoc "Group to run the service as";
            };

            openFirewall = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = lib.mdDoc "Whether to open the firewall for the specified port";
            };
          };
          
          config = lib.mkIf cfg.enable {
            users.users.${cfg.user} = lib.mkIf (cfg.user == "notifications-server") {
              isSystemUser = true;
              group = cfg.group;
              description = "Notifications server user";
            };
            
            users.groups.${cfg.group} = lib.mkIf (cfg.group == "notifications-server") {};
            
            systemd.services.notifications-server = {
              description = "Notifications Server";
              wantedBy = [ "multi-user.target" ];
              after = [ "network.target" ];
              
              serviceConfig = {
                Type = "exec";
                User = cfg.user;
                Group = cfg.group;
                ExecStart = "${pkg}/bin/notifications-server --hostname ${cfg.hostname} --port ${toString cfg.port} --notify-cmd ${lib.escapeShellArg cfg.notifyCommand} --gotify-host ${cfg.gotifyHost}";
                Restart = "on-failure";
                RestartSec = "5s";
                
                # Security hardening
                NoNewPrivileges = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                ProtectKernelTunables = true;
                ProtectKernelModules = true;
                ProtectControlGroups = true;
                PrivateTmp = true;
                PrivateDevices = true;
                RestrictSUIDSGID = true;
                RestrictRealtime = true;
                RestrictNamespaces = true;
                LockPersonality = true;
                MemoryDenyWriteExecute = true;
                SystemCallArchitectures = "native";
                SystemCallFilter = [ "@system-service" "~@privileged" "~@resources" ];
                
                # Allow network access
                PrivateNetwork = false;
                
                # Environment
                EnvironmentFile = cfg.gotifyTokenFile;
              };
              
              environment = {
                RUST_LOG = "info";
              };
            };
            
            networking.firewall = lib.mkIf cfg.openFirewall {
              allowedTCPPorts = [ cfg.port ];
            };
          };
        };
    };
}
