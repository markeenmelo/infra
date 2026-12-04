let
  port = 4000;
  model = "gpt-6.2-astra";
  tokenDir = "/var/lib/litellm/chatgpt";
in
{
  flake.modules.nixos.litellm =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      env = config.sops.templates."litellm.env".path;
      seed = pkgs.writeShellApplication {
        name = "litellm-seed";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          new=$(sha256sum < "$CREDENTIALS_DIRECTORY/chatgpt-auth")
          if [ "$new" != "$(cat ${tokenDir}/seeded 2> /dev/null)" ]; then
            install -m 0600 "$CREDENTIALS_DIRECTORY/chatgpt-auth" ${tokenDir}/auth.json
            printf '%s\n' "$new" > ${tokenDir}/seeded
          fi
        '';
      };
    in
    {
      sops = {
        secrets = {
          litellm-chatgpt-auth = {
            key = "litellm/chatgpt-auth";
            restartUnits = [ "litellm.service" ];
          };
          litellm-master-key = {
            key = "litellm/master-key";
            restartUnits = [ "forgejo-config.timer" ];
          };
        };
        templates."litellm.env" = {
          content = "LITELLM_MASTER_KEY=${config.sops.placeholder.litellm-master-key}\n";
          restartUnits = [ "litellm.service" ];
        };
      };
      services.litellm = {
        enable = true;
        inherit port;
        settings = {
          model_list = [
            {
              model_name = model;
              litellm_params.model = "chatgpt/${model}";
            }
          ];
          general_settings.master_key = "os.environ/LITELLM_MASTER_KEY";
        };
        environmentFile = env;
      };
      # shortcut: upstream's tmpfiles rules make /var/lib/litellm a real directory on the rolled-back root, which DynamicUser cannot move onto the preserved /var/lib/private/litellm, and L+ replaces one a failed start left before the next reboot; drop once nixpkgs stops creating them
      systemd.tmpfiles.rules = [ "L+ /var/lib/litellm - - - - private/litellm" ];
      assertions = [
        {
          assertion = config.systemd.services.litellm.serviceConfig.DynamicUser or false;
          message = "litellm no longer runs with DynamicUser, so its state would be in /var/lib/litellm, which the L+ tmpfiles rule in litellm.nix deletes; drop that rule";
        }
      ];
      systemd.services.litellm = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        environment.CHATGPT_TOKEN_DIR = tokenDir;
        serviceConfig = {
          LoadCredential = "chatgpt-auth:${config.sops.secrets.litellm-chatgpt-auth.path}";
          StateDirectory = [ "litellm/chatgpt" ];
          ExecStartPre = [ (lib.getExe seed) ];
        };
      };
      security.polkit.extraConfig = ''
        polkit.addRule(function (action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" && subject.user == "litellm-probe" &&
            action.lookup("unit") == "litellm.service" && action.lookup("verb") == "restart") {
            return polkit.Result.YES;
          }
        });
      '';
      systemd.services.litellm-probe = {
        description = "Ask the ChatGPT model through LiteLLM for one word, restarting LiteLLM once, and failing once its sign-in no longer works";
        wants = [ "litellm.service" ];
        after = [ "litellm.service" ];
        startAt = "hourly";
        path = [
          pkgs.curl
          pkgs.jaq
          config.systemd.package
        ];
        enableStrictShellChecks = true;
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          EnvironmentFile = env;
          TimeoutStartSec = "10min";
        };
        script = ''
          set -o pipefail
          ask() {
            printf 'Authorization: Bearer %s\n' "$LITELLM_MASTER_KEY" |
              curl -sS --fail-with-body --max-time 60 --retry 12 --retry-delay 5 --retry-max-time 120 --retry-connrefused -H @- -H 'Content-Type: application/json' \
                --data '{"model":"${model}","messages":[{"role":"user","content":"Reply with the single word ok."}]}' \
                http://127.0.0.1:${toString port}/v1/chat/completions
          }
          if ! reply=$(ask); then
            printf '%s\nlitellm-probe: restarting litellm, which loads the model and its sign-in only at start\n' "$reply" >&2
            systemctl restart litellm.service
            reply=$(ask) || {
              printf '%s\n' "$reply" >&2
              exit 1
            }
          fi
          jaq -er '"\(.model) answered: \(.choices[0].message.content // error("no answer in \(.)"))"' <<< "$reply"
        '';
      };
      # shortcut: the review job holds the master key, which also opens LiteLLM's admin routes, so a same-repo branch that edits review.yml can take it; give the job a model-only virtual key once LiteLLM has a database
      systemd.services.forgejo-config = lib.mkIf config.services.forgejo.enable {
        serviceConfig.LoadCredential = [ "litellm-key:${config.sops.secrets.litellm-master-key.path}" ];
        script = lib.mkAfter ''
          jaq -n --rawfile value "$CREDENTIALS_DIRECTORY/litellm-key" -f ${pkgs.writeText "actions-secret.jq" ''{data: ($value | rtrimstr("\n"))}''} |
            api -X PUT "$base/repos/marcos/infra/actions/secrets/LITELLM_KEY" --data @- > /dev/null
        '';
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/litellm";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
    };
}
