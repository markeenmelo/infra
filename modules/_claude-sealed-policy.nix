pkgs: claudeCode:
let
  readAgainst = [
    "2.1.211"
    "2.1.337"
    "2.1.354"
  ];
in
assert pkgs.lib.assertMsg (builtins.elem claudeCode readAgainst)
  "_claude-sealed-policy.nix: Claude Code ${claudeCode} is not one the deny list was read against; read its tools (services/jobops.md), check it reads the _claude-privacy.nix switches, and add it to readAgainst";
pkgs.writeText "managed-settings.json" (
  builtins.toJSON {
    env = pkgs.lib.mergeAttrsList [
      (import ./_claude-privacy.nix)
      {
        DISABLE_UPDATES = "1";
        DISABLE_AUTOUPDATER = "1";
      }
    ];
    allowedMcpServers = [ ];
    permissions.disableBypassPermissionsMode = "disable";
    permissions.deny = [
      "Agent"
      "Artifact"
      "ArtifactCheck"
      "ArtifactComments"
      "ArtifactData"
      "Bash"
      "BashOutput"
      "CronCreate"
      "CronDelete"
      "CronList"
      "DesignSync"
      "Edit"
      "EnterWorktree"
      "ExitWorktree"
      "Glob"
      "Grep"
      "KillShell"
      "LSP"
      "ListAgents"
      "ListMcpResourcesTool"
      "LS"
      "McpTaskCheck"
      "Monitor"
      "MultiEdit"
      "NotebookEdit"
      "NotebookRead"
      "PushNotification"
      "Read"
      "ReadMcpResourceDirTool"
      "ReadMcpResourceTool"
      "RemoteTrigger"
      "ReportFindings"
      "ScheduleWakeup"
      "SendMessage"
      "SendUserFile"
      "Skill"
      "SlashCommand"
      "Task"
      "TaskOutput"
      "TaskStop"
      "ToolSearch"
      "WebFetch"
      "WebSearch"
      "Workflow"
      "Write"
    ];
  }
)
