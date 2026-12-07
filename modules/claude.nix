{
  config,
  inputs,
  lib,
  ...
}:
let
  grafana = {
    args = [
      "--disable-write"
      "--enabled-tools=search,datasource,prometheus,loki,alerting,dashboard,folder,annotations,navigation,api"
    ];
    url = "https://grafana.${config.fleet.domain}";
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
  mcpServers = pkgs: {
    nixos = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-nixos;
    };
    grafana = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-grafana;
      inherit (grafana) args;
      env = {
        GRAFANA_URL = grafana.url;
        GRAFANA_SERVICE_ACCOUNT_TOKEN = "\${GRAFANA_SERVICE_ACCOUNT_TOKEN}";
      };
    };
    fetch = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-server-fetch;
    };
    searxng = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-searxng;
      env.SEARXNG_URL = "https://search.${config.fleet.domain}";
    };
    opentofu = {
      type = "stdio";
      command = lib.getExe pkgs.opentofu-mcp-server;
    };
    github = {
      type = "stdio";
      command = lib.getExe pkgs.github-mcp-server;
      args = [
        "stdio"
        "--read-only"
        "--toolsets"
        "context,repos,issues,pull_requests"
      ];
      env.GITHUB_PERSONAL_ACCESS_TOKEN = "\${GITHUB_PERSONAL_ACCESS_TOKEN}";
    };
  };
  mcpConfig = pkgs: (pkgs.formats.json { }).generate "mcp.json" { mcpServers = mcpServers pkgs; };
  llm = pkgs: inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  rtkHook = pkgs: {
    matcher = "Bash";
    hooks = [
      {
        type = "command";
        command = "${lib.getExe (llm pkgs).rtk} hook claude";
      }
    ];
  };
in
{
  flake.modules = {
    nixos.claude-agent =
      { config, pkgs, ... }:
      let
        json = pkgs.formats.json { };
        plugin = pkgs.runCommand "claude-agent-plugin" { } ''
          install -Dm644 ${
            # the name Home Manager gave its generated plugin, kept so the tools stay mcp__plugin_hm_*
            json.generate "plugin.json" { name = "hm"; }
          } $out/.claude-plugin/plugin.json
          install -Dm644 ${mcpConfig pkgs} $out/.mcp.json
          install -Dm644 ${json.generate "lsp.json" (lspServers pkgs)} $out/.lsp.json
          mkdir $out/skills
          cp -r ${typesafeSkill} $out/skills/typesafe-ai
        '';
      in
      {
        assertions = [
          {
            assertion = lib.any (user: user.xdg.configFile ? "ponytail/config.json") (
              lib.attrValues (config.home-manager.users or { })
            );
            message = "claude-agent: no Home Manager user declares ~/.config/ponytail/config.json, which agent-tools does, so Claude Code and Cursor would run ponytail at its own default instead of the fleet's level";
          }
        ];
        environment = {
          systemPackages = [
            (llm pkgs).claude-code
            pkgs.nodejs
            (llm pkgs).rtk
          ];
          etc."claude-code/managed-settings.json".text = builtins.toJSON {
            inherit attribution;
            env = {
              RTK_SUPPRESS_HOOK_WARNING = "1";
              ANTHROPIC_MODEL = "claude-opus-5-5";
              CLAUDE_CODE_PLUGIN_DIRS = lib.concatStringsSep ":" ([ "${plugin}" ] ++ agentPlugins);
            };
            hooks.PreToolUse = [ (rtkHook pkgs) ];
          };
          etc."cursor/hooks.json".source = json.generate "cursor-hooks.json" {
            version = 1;
            hooks = {
              sessionStart = [
                {
                  command = "${lib.getExe pkgs.nodejs} ${inputs.ponytail}/hooks/ponytail-activate.js";
                  timeout = 15;
                }
              ];
              beforeSubmitPrompt = [
                {
                  command = "${lib.getExe pkgs.nodejs} ${inputs.ponytail}/hooks/ponytail-mode-tracker.js";
                  timeout = 15;
                }
              ];
            };
          };
        };
      };

    homeManager.agent-tools =
      { config, pkgs, ... }:
      {
        programs.pi-coding-agent = {
          enable = true;
          package = (llm pkgs).pi;
          settings = {
            enableInstallTelemetry = false;
            defaultProvider = "kimi-coding";
            defaultModel = "k3.1-pro";
            packages = [ "${inputs.ponytail}" ];
          };
        };
        xdg.configFile."ponytail/config.json" = {
          source = (pkgs.formats.json { }).generate "ponytail-config.json" { defaultMode = "ultra"; };
          force = true;
        };
        home.file = {
          "${config.programs.pi-coding-agent.configDir}/mcp.json".source = mcpConfig pkgs;
          "${config.programs.pi-coding-agent.configDir}/skills/typesafe-ai".source = typesafeSkill;
          ".cursor/mcp.json".source = mcpConfig pkgs;
        };
      };
  };
}
