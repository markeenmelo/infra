{
  config,
  inputs,
  lib,
  ...
}:
let
  mcp = import ./_mcp.nix {
    inherit (config.fleet) domain;
    inherit lib;
  };
  attribution = {
    commit = "";
    pr = "";
  };
  lspServers = pkgs: {
    nix = {
      command = lib.getExe pkgs.nixd;
      extensionToLanguage.".nix" = "nix";
    };
    clangd = {
      command = lib.getExe' pkgs.clang-tools "clangd";
      extensionToLanguage = {
        ".c" = "c";
        ".h" = "c";
        ".cpp" = "cpp";
        ".cc" = "cpp";
        ".hpp" = "cpp";
      };
    };
    python = {
      command = lib.getExe pkgs.ty;
      args = [ "server" ];
      extensionToLanguage.".py" = "python";
    };
    typescript = {
      command = lib.getExe pkgs.typescript-language-server;
      args = [ "--stdio" ];
      extensionToLanguage = {
        ".ts" = "typescript";
        ".tsx" = "typescriptreact";
        ".js" = "javascript";
        ".jsx" = "javascriptreact";
        ".mjs" = "javascript";
      };
    };
    lua = {
      command = lib.getExe pkgs.lua-language-server;
      extensionToLanguage.".lua" = "lua";
    };
    terraform = {
      command = lib.getExe pkgs.terraform-ls;
      args = [ "serve" ];
      extensionToLanguage = {
        ".tf" = "terraform";
        ".tofu" = "terraform";
      };
    };
    bash = {
      command = lib.getExe pkgs.bash-language-server;
      args = [ "start" ];
      extensionToLanguage = {
        ".sh" = "shellscript";
        ".bash" = "shellscript";
      };
    };
    rust = {
      command = lib.getExe pkgs.rust-analyzer;
      extensionToLanguage.".rs" = "rust";
    };
  };
  typesafeSkill = "${inputs.typesafe-skills}/skills/typesafe-ai";
  agentPlugins = [
    "${inputs.ponytail}"
  ]
  ++ map (plugin: "${inputs.claude-plugins-official}/plugins/${plugin}") [
    "skill-creator"
    "claude-md-management"
  ];
  rtkHook = pkgs: {
    matcher = "Bash";
    hooks = [
      {
        type = "command";
        command = "${lib.getExe pkgs.rtk} hook claude";
      }
    ];
  };
  plugin =
    pkgs:
    let
      json = pkgs.formats.json { };
    in
    pkgs.runCommand "claude-agent-plugin" { } ''
      install -Dm644 ${
        # the name Home Manager gave its generated plugin, kept so the tools stay mcp__plugin_hm_*
        json.generate "plugin.json" { name = "hm"; }
      } $out/.claude-plugin/plugin.json
      install -Dm644 ${json.generate "mcp.json" (mcp pkgs)} $out/.mcp.json
      install -Dm644 ${json.generate "lsp.json" (lspServers pkgs)} $out/.lsp.json
      mkdir $out/skills
      cp -r ${typesafeSkill} $out/skills/typesafe-ai
    '';
  managedSettings =
    pkgs:
    builtins.toJSON {
      inherit attribution;
      disableClaudeAiConnectors = true;
      env = lib.mergeAttrsList [
        (import ./_claude-privacy.nix)
        {
          RTK_SUPPRESS_HOOK_WARNING = "1";
          ANTHROPIC_MODEL = "claude-opus-5-6";
          CLAUDE_CODE_PLUGIN_DIRS = lib.concatStringsSep ":" ([ "${plugin pkgs}" ] ++ agentPlugins);
        }
      ];
      hooks.PreToolUse = [ (rtkHook pkgs) ];
    };
in
{
  flake.modules = {
    nixos.desktop.environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
      disableClaudeAiConnectors = true;
      env = import ./_claude-privacy.nix;
      permissions.disableBypassPermissionsMode = "disable";
    };
    nixos.claude-agent =
      { config, pkgs, ... }:
      {
        assertions = [
          {
            assertion = lib.any (user: user.xdg.configFile ? "ponytail/config.json") (
              lib.attrValues (config.home-manager.users or { })
            );
            message = "claude-agent: no Home Manager user declares ~/.config/ponytail/config.json, which the ponytail Home Manager module does, so Claude Code would run ponytail at its own default instead of the fleet's level";
          }
        ];
        environment = {
          systemPackages = [
            inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
            pkgs.nodejs
            pkgs.rtk
          ];
          etc."claude-code/managed-settings.json".text = managedSettings pkgs;
        };
      };
  };
}
