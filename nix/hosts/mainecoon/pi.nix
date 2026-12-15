{ inputs, pkgs, ... }:
let
  inference = import ./inference.nix;
in
{
  home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi ];

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    providers = {
      mainecoon = {
        baseUrl = "http://127.0.0.1:8080/v1";
        api = "openai-completions";
        apiKey = "dummy";
        compat = {
          supportsDeveloperRole = false;
          maxTokensField = "max_tokens";
        };
        models = if inference.useStrata then [
          {
            inherit (inference) id contextWindow;
            name = "Qwen4 35B-A3B Compact (mainecoon / Strata)";
            reasoning = true;
            input = [ "text" ];
            maxTokens = 16384;
            cost = {
              input = 0;
              output = 0;
              cacheRead = 0;
              cacheWrite = 0;
            };
          }
        ] else [
          {
            id = "Qwen4-35B-A3B-Enpitsu-JA-v2-Q4_K_M";
            name = "Qwen4 35B-A3B Enpitsu-JA v2 (mainecoon)";
            reasoning = true;
            input = [ "text" "image" ];
            contextWindow = 131072;
            maxTokens = 32768;
            cost = {
              input = 0;
              output = 0;
              cacheRead = 0;
              cacheWrite = 0;
            };
          }
          {
            id = "Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS";
            name = "Qwen4 35B-A3B GSQ-RCO IQ3_XXS (mainecoon / 高速)";
            reasoning = true;
            input = [ "text" "image" ];
            contextWindow = 32768;
            maxTokens = 16384;
            cost = {
              input = 0;
              output = 0;
              cacheRead = 0;
              cacheWrite = 0;
            };
          }
          {
            id = "Qwen4-35B-A3B-UD-Q4_K_XL";
            name = "Qwen4 35B-A3B UD-Q4_K_XL (mainecoon)";
            reasoning = true;
            input = [ "text" "image" ];
            contextWindow = 131072;
            maxTokens = 32768;
            cost = {
              input = 0;
              output = 0;
              cacheRead = 0;
              cacheWrite = 0;
            };
          }
        ];
      };
    };
  };
}
