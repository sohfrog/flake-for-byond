{
  description = "Dream Seeker, BYOND's Windows client, under Wine";

  # The revision Dream Seeker was tested on: Wine 11.21 (Staging). Wine 11.0 does not run WebView2.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/2786a2a72088ecf32aea5b3ec52099e6a7cff78f";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      wine = pkgs.winePackages.staging;
      dreamseeker = pkgs.writeShellApplication {
        name = "dreamseeker";
        runtimeInputs = [
          wine
          pkgs.coreutils
          pkgs.curl
          pkgs.unzip
          pkgs.cabextract
          pkgs.osslsigncode
          pkgs.gnugrep
          pkgs.gnused
        ];
        text = ''
          WINE_BUILD=${wine}
          MESA32=${pkgs.pkgsi686Linux.mesa}
          CA_BUNDLE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
          ${builtins.readFile ./dreamseeker.sh}
        '';
      };
    in
    {
      packages.${system}.default = dreamseeker;
      apps.${system}.default = {
        type = "app";
        program = "${dreamseeker}/bin/dreamseeker";
      };
      formatter.${system} = pkgs.nixfmt;
    };
}
