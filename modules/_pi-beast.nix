{
  host,
  port,
  context,
}:
{
  baseUrl = "http://${host}:${toString port}/v1";
  api = "openai-completions";
  apiKey = "none";
  models = [
    {
      id = "default";
      name = "beast local";
      contextWindow = context;
      maxTokens = context / 4;
    }
  ];
}
