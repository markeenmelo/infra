# shortcut: nixpkgs has no Wallos package or module, so this and wallos.nix are ours; use nixpkgs' and drop this file and the pin once it ships them
{
  src,
  dataDir,
  runCommand,
}:
runCommand "wallos" { } ''
  cp -r ${src} "$out"
  chmod -R u+w "$out"
  rm -r "$out"/{.github,.tmp,db,dev,tests}
  ln -s ${dataDir}/db "$out/db"
  ln -s ${dataDir}/tmp "$out/.tmp"
  ln -s ${dataDir}/logos "$out/images/uploads/logos"
''
