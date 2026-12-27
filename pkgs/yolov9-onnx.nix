{
  src,
  weights,
  frigate,
  python3,
  runCommand,
}:
runCommand "yolov9-s-320"
  {
    nativeBuildInputs = [
      (python3.withPackages (ps: [
        ps.ipython
        ps.matplotlib
        ps.onnx
        ps.onnxscript
        ps.opencv4
        ps.packaging
        ps.pandas
        ps.psutil
        ps.pyyaml
        ps.requests
        ps.scipy
        ps.seaborn
        ps.torch
        ps.torchvision
        ps.tqdm
      ]))
    ];
  }
  ''
    export HOME=$TMPDIR
    mkdir $out
    PYTHONPATH=${src} python3 - ${weights} $out/model.onnx <<'PY'
    import sys
    import types

    import packaging.version
    import torch

    sys.modules["pkg_resources"] = types.SimpleNamespace(
        parse_version=packaging.version.parse
    )
    from models.yolo import DDetect

    weights, out = sys.argv[1:]
    checkpoint = torch.load(weights, map_location="cpu", weights_only=False)
    model = (checkpoint.get("ema") or checkpoint["model"]).float().fuse().eval()
    for module in model.modules():
        if isinstance(module, DDetect):
            module.export = True
    image = torch.zeros(1, 3, 320, 320)
    model(image)
    torch.onnx.export(
        model,
        (image,),
        out,
        dynamo=False,
        opset_version=17,
        input_names=["images"],
        output_names=["output0"],
    )
    PY
    cp ${frigate.src}/docker/main/rootfs/labelmap/coco-80.txt $out/labelmap.txt
  ''
