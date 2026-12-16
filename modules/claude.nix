{
  config,
  inputs,
  lib,
  ...
}:
let
  theme = hm: "${hm.xdg.cacheHome}/noctalia/claude-code.json";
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
      env = {
        RTK_SUPPRESS_HOOK_WARNING = "1";
        ANTHROPIC_MODEL = "claude-opus-5-5";
        CLAUDE_CODE_PLUGIN_DIRS = lib.concatStringsSep ":" ([ "${plugin pkgs}" ] ++ agentPlugins);
      };
      hooks.PreToolUse = [ (rtkHook pkgs) ];
    };
  inherit (config.flake.modules.homeManager) ponytail;
in
{
  flake.modules = {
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
            (llm pkgs).claude-code
            pkgs.nodejs
            (llm pkgs).rtk
          ];
          etc."claude-code/managed-settings.json".text = managedSettings pkgs;
        };
      };

    nixos.claude =
      { pkgs, ... }@nixos:
      let
        jail = (import inputs.jail-nix { }).init pkgs;
        jailed =
          name: entry:
          jail name entry (
            c:
            let
              home = path: c.noescape ''"$HOME/${path}"'';
            in
            with c;
            [
              (add-runtime ''
                project() {
                  case $1 in
                    "$HOME"/.paseo/worktrees/?*) ;;
                    "$HOME"/.*) return 1 ;;
                    "$HOME"/?*) ;;
                    *) return 1 ;;
                  esac
                }
                cwd=$(pwd -P)
                if ! project "$cwd"; then
                  echo "${name}: run it in a project directory under your home, not a hidden one; the jail mounts it read-write" >&2
                  exit 1
                fi
                if top=$(${lib.getExe pkgs.git} -C "$cwd" rev-parse --show-toplevel 2>/dev/null); then
                  if [ "$top" != "$cwd" ]; then
                    echo "${name}: run it at the repository's root, $top, whose .git the jail needs" >&2
                    exit 1
                  fi
                  common=$(realpath "$(${lib.getExe pkgs.git} -C "$cwd" rev-parse --git-common-dir)")
                  case $common in
                    "$cwd"/*) ;;
                    *)
                      gitdir=$(realpath "$(${lib.getExe pkgs.git} -C "$cwd" rev-parse --git-dir)")
                      case $cwd in
                        "$HOME"/.paseo/worktrees/?*) ;;
                        *) gitdir= ;;
                      esac
                      if [ -z "$gitdir" ] || [ "$(dirname "$gitdir")" != "$common/worktrees" ] ||
                        [ "$(realpath "$(cat "$gitdir/gitdir" 2>/dev/null)" 2>/dev/null)" != "$cwd/.git" ] ||
                        ! project "$common"; then
                        echo "${name}: $cwd's git directory, $common, lies outside it and is not the main repository of this Paseo worktree" >&2
                        exit 1
                      fi
                      RUNTIME_ARGS+=(--bind "$common" "$common")
                      ;;
                  esac
                elif [ -n "$(${lib.getExe' pkgs.findutils "find"} "$cwd" -mindepth 2 -maxdepth 3 -name .git -print -quit 2>/dev/null)" ]; then
                  echo "${name}: $cwd holds repositories; run it in one of them, not the directory that groups them" >&2
                  exit 1
                fi
                mkdir -p "$HOME/.claude/themes" "$HOME/.config/ponytail/band"
              '')
              # shortcut: the agent can plant .git/config, hooks, .envrc or a shellHook that the operator's git, direnv and Nix run unjailed; give it its own clone pushing as the agents' forge account if that matters
              mount-cwd
              time-zone
              (share-ns "net")
              (runtime-deep-ro-bind "/etc/hosts")
              (runtime-deep-ro-bind "/etc/nsswitch.conf")
              (runtime-deep-ro-bind "/etc/ssl")
              (write-text "/etc/resolv.conf" "nameserver ${dns}\n")
              (readwrite (home ".claude"))
              (try-ro-bind (theme nixos.config.home-manager.users.marcos) (home ".claude/themes/noctalia.json"))
              (set-env "CLAUDE_CONFIG_DIR" (home ".claude"))
              (set-env "PAGER" "cat")
              (set-env "GIT_PAGER" "cat")
              (readonly "/nix/store")
              (try-readonly (home ".config/git"))
              (try-readonly (home ".config/ponytail"))
              # shortcut: the agent can write board.html, the ledger CSVs and symlinks here, safe only while nothing outside the jail opens or reads the band; move it out of the jail if something ever does
              (readwrite (home ".config/ponytail/band"))
              (bind-pkg "/etc/claude-code/managed-settings.json" (
                pkgs.writeText "managed-settings.json" (managedSettings pkgs)
              ))
              (try-fwd-env "COLORTERM")
              (try-fwd-env "GRAFANA_SERVICE_ACCOUNT_TOKEN")
              (try-fwd-env "SPARKYFITNESS_API_KEY")
              (try-fwd-env "GITHUB_PERSONAL_ACCESS_TOKEN")
              (add-pkg-deps [
                pkgs.bashInteractive
                pkgs.curl
                pkgs.diffutils
                pkgs.findutils
                pkgs.gawk
                pkgs.git
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gnutar
                pkgs.gzip
                pkgs.jaq
                pkgs.nodejs
                pkgs.ripgrep
                pkgs.which
                (llm pkgs).rtk
              ])
            ]
          );
        wrapped =
          name: entry:
          pkgs.writeShellScriptBin name ''
            exec /run/wrappers/bin/sg claude-jail -c "exec ${lib.getExe' pkgs.passt "pasta"} --config-net --quiet --no-map-gw --dns-forward ${dns} -t none -u none -T none -U none -- ${lib.getExe (jailed name entry)} ''${1+$(printf '%q ' "$@")}"
          '';
        bastion = config.fleet.hosts.bastion;
        dns = "169.254.1.53";
      in
      {
        environment.systemPackages = [ (wrapped "claude" (llm pkgs).claude-code) ];
        assertions = [
          {
            assertion = (llm pkgs).claude-agent-acp.version == "0.118.0";
            message = "claude-agent-acp is now ${(llm pkgs).claude-agent-acp.version}; before raising this, check that it still never calls the ACP client's readTextFile, writeTextFile or createTerminal, which Zed serves outside the jail, and drop the Zed agent server if it does";
          }
        ];
        home-manager.users.marcos.programs.zed-editor.userSettings.agent_servers."Claude Code" = {
          type = "custom";
          command = lib.getExe (wrapped "claude-acp" (llm pkgs).claude-agent-acp);
        };
        users.groups.claude-jail.members = [ "marcos" ];
        # shortcut: bastion's 443 is its whole LAN proxy, every web app and the admin paths the public one denies, kept for the Grafana and SearXNG MCP servers; narrow it to a port serving those two once one exists
        networking.nftables.tables.claude-jail = {
          family = "inet";
          content = ''
            chain output {
              type filter hook output priority -150; policy accept;
              meta skgid "claude-jail" ip daddr { ${bastion.tailnetAddress}${
                lib.optionalString (bastion.lan != null) ", ${bastion.lan.address}"
              } } tcp dport 443 accept
              meta skgid "claude-jail" ip daddr { ${lib.concatStringsSep ", " (import ./_private-ranges.nix)} } reject
              meta skgid "claude-jail" oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              meta skgid "claude-jail" oifname "lo" reject
              meta skgid "claude-jail" meta nfproto ipv6 reject
            }
          '';
        };
        networking.nftables.preCheckRuleset = ''
          sed -i 's/skgid "claude-jail"/skgid nogroup/g' ruleset.conf
        '';
        home-manager.users.marcos.imports = [
          config.flake.modules.homeManager.claude
          ponytail
        ];
      };

    homeManager.claude = hm: {
      programs.noctalia.settings = {
        theme.templates.user.claude-code = {
          input_path = "${inputs.noctalia-templates}/claude-code/claude-code.json";
          output_path = theme hm.config;
        };
        plugins.enabled = [ "jrohland/claudecode" ];
        bar.default.end = lib.mkBefore [ "claude" ];
        widget.claude.type = "jrohland/claudecode:pill";
      };
    };
  };
}
