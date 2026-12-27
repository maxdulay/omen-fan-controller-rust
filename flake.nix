{
	inputs = {
		nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
		flake-parts.url = "github:hercules-ci/flake-parts";
		rust-overlay.url = "github:oxalica/rust-overlay";
		rust-overlay.inputs.nixpkgs.follows = "nixpkgs";
	};

	outputs =
		inputs:
		inputs.flake-parts.lib.mkFlake { inherit inputs; } {
			systems = [ "x86_64-linux" ];

			perSystem =
				{ pkgs, system, ... }:
				let
					runtimeDeps = [ ];
					buildDeps = [ ];

					cargoToml = builtins.fromTOML (builtins.readFile ./Cargo.toml);
					toolchain = pkgs.rust-bin.stable.latest.minimal;

					rustPackage =
						features:
						(pkgs.makeRustPlatform {
							cargo = toolchain;
							rustc = toolchain;
						}).buildRustPackage
							{
								pname = cargoToml.package.name;
								inherit (cargoToml.package) version;
								src = ./.;
								cargoLock.lockFile = ./Cargo.lock;
								buildFeatures = features;
								buildInputs = runtimeDeps;
								nativeBuildInputs = buildDeps;
								meta.mainProgram = cargoToml.package.name;
							};
				in
				{
					_module.args.pkgs = import inputs.nixpkgs {
						inherit system;
						overlays = [ (import inputs.rust-overlay) ];
					};

					packages.default = rustPackage [ ];
					packages.omen-rust = rustPackage [ ];

					devShells.default = pkgs.mkShell {
						nativeBuildInputs = buildDeps ++ [ pkgs.rust-bin.stable.latest.default ];
						buildInputs = runtimeDeps;
					};
				};

			flake.nixosModules.default =
				{ config, lib, pkgs, ... }:
				let
					cfg = config.services.rustfancontrol;
				in
				{
					options.services.rustfancontrol = {
						enable = lib.mkEnableOption "rustfancontrol service";

						package = lib.mkOption {
							type = lib.types.package;
							default = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.default;
							defaultText = lib.literalExpression "rustfancontrol.packages.\${system}.default";
							description = "The rustfancontrol package to run.";
						};
					};

					config = lib.mkIf cfg.enable {
						systemd.services.rustfancontrol = {
							description = "Fan controller for OMEN 17";
							wantedBy = [ "multi-user.target" ];
							serviceConfig = {
								ExecStart = lib.getExe cfg.package;
								Restart = "on-failure";
								RestartSec = "5s";
							};
						};
					};
				};
		};
}
