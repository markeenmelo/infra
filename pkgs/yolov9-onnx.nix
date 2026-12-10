{
  python3,
  runCommand,
  src,
  weights,
}:
let
  size = 320;
in
runCommand "yolov9-onnx"
  {
    passthru = { inherit size; };
    nativeBuildInputs = [
      (python3.withPackages (ps: [
        ps.ipython
        ps.matplotlib
        ps.onnx
        ps.onnxscript
        ps.onnxslim
        ps.opencv4
        ps.packaging
        ps.pandas
        ps.pillow
        ps.psutil
        ps.pyyaml
        ps.requests
        ps.seaborn
        ps.torch
        ps.torchvision
        ps.tqdm
      ]))
    ];
  }
  ''
    cp -r ${src} yolov9
    chmod -R u+w yolov9
    cd yolov9
    substituteInPlace models/experimental.py \
      --replace-fail "torch.load(attempt_download(w), map_location='cpu')" "torch.load(attempt_download(w), map_location='cpu', weights_only=False)"
    substituteInPlace utils/general.py \
      --replace-fail "import pkg_resources as pkg" "import packaging.version" \
      --replace-fail "pkg.parse_version(x)" "packaging.version.parse(x)" \
      --replace-fail "pkg.require(r)" "pass" \
      --replace-fail "except (pkg.VersionConflict, pkg.DistributionNotFound):" "except ImportError:"
    cp ${weights} model.pt
    export HOME=$TMPDIR MPLCONFIGDIR=$TMPDIR
    python export.py --weights model.pt --imgsz ${toString size} --include onnx
    mkdir $out
    onnxslim model.onnx $out/model.onnx
    python -c 'import yaml; print("\n".join(yaml.safe_load(open("data/coco.yaml"))["names"].values()))' > $out/labelmap.txt
  ''
