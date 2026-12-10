{ src, callPackage }:
let
  paseo = callPackage ./paseo.nix { inherit src; };
in
callPackage "${src}/nix/desktop-package.nix" {
  inherit paseo;
  buildVersion = paseo.version;
}
