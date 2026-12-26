{
  src,
  claude-code,
  python3Packages,
}:
let
  dependencies = with python3Packages; [
    claude-agent-sdk
    fastapi
    httptools
    httpx
    opentelemetry-api
    pydantic
    python-dotenv
    python-multipart
    slowapi
    sse-starlette
    uvicorn
    uvloop
  ];
in
python3Packages.buildPythonApplication {
  name = "claude-code-openai-wrapper";
  inherit src dependencies;
  pyproject = false;
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/claude-code-openai-wrapper
    cp -r src $out/share/claude-code-openai-wrapper
    makeWrapper ${python3Packages.uvicorn}/bin/uvicorn $out/bin/claude-code-openai-wrapper \
      --prefix PATH : ${claude-code}/bin \
      --prefix PYTHONPATH : $out/share/claude-code-openai-wrapper:${python3Packages.makePythonPath dependencies} \
      --add-flags src.main:app
    runHook postInstall
  '';
  nativeCheckInputs = with python3Packages; [
    hypothesis
    openai
    pytest-asyncio
    pytest-cov-stub
    pytestCheckHook
    requests
  ];
  # shortcut: these two check the flag spelling of a newer claude-agent-sdk than nixpkgs has; drop this once it catches up
  disabledTests = [
    "test_run_completion_with_system_prompt"
    "test_text_system_prompt_format"
  ];
  meta.mainProgram = "claude-code-openai-wrapper";
}
