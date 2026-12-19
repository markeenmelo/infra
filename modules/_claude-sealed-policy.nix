pkgs:
pkgs.writeText "managed-settings.json" (
  builtins.toJSON {
    env = {
      DISABLE_UPDATES = "1";
      DISABLE_AUTOUPDATER = "1";
    };
    allowedMcpServers = [ ];
    permissions.deny = [
      "Agent"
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
      "Monitor"
      "MultiEdit"
      "NotebookEdit"
      "NotebookRead"
      "PushNotification"
      "Read"
      "ReadMcpResourceTool"
      "RemoteTrigger"
      "ScheduleWakeup"
      "SendMessage"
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
