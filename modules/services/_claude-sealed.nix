pkgs: {
  # shortcut: nothing moves this version; to bump it, read the deny list below against the new version's tools (services/jobops.md) and check it still reads the _claude-privacy.nix switches
  package = pkgs.claude-code.override {
    manifest = {
      version = "2.1.354";
      platforms.linux-x64 = {
        binary = "claude.zst";
        checksum = "0c55b4b22dc71e21a9083c3850a413c9659d820ef7fd56dd3faaacd463317b3b";
      };
    };
  };
  policy = pkgs.writeText "managed-settings.json" (
    builtins.toJSON {
      env = pkgs.lib.mergeAttrsList [
        (import ../guests/_claude-privacy.nix)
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
  );
}
