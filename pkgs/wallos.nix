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
