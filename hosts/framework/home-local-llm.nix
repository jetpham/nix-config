{ config, pkgs, ... }:

let
  llama = pkgs.llama-cpp.override { vulkanSupport = true; };
  modelDirectory = "${config.home.homeDirectory}/Documents/local-models/huihui-qwen3.6";
  modelFile = "${modelDirectory}/model.gguf";
  modelId = "huihui-qwen3.6-35b-a3b-q4-k";
  revision = "1fbb5305060b5365c84879612a619d0d2c0b137a";
  checksum = "63b75afb4b68fc61059c78115b580037074de88146e0762f4a496081e410cf81";
  download = pkgs.writeShellApplication {
    name = "local-llm-download";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.util-linux
    ];
    text = ''
      mkdir -p ${modelDirectory}
      exec 9>${modelDirectory}/download.lock
      flock 9
      if [ -f ${modelFile} ]; then
        exit 0
      fi
      curl --fail --location --retry 10 --retry-delay 5 \
        --connect-timeout 30 --speed-limit 1024 --speed-time 120 \
        --continue-at - --output ${modelFile}.part \
        https://huggingface.co/huihui-ai/Huihui-Qwen3.6-35B-A3B-abliterated-MTP-GGUF/resolve/${revision}/Huihui-Qwen3.6-35B-A3B-abliterated-ggml-model-Q4_K.gguf
      printf '%s  %s\n' '${checksum}' '${modelFile}.part' | sha256sum --check
      mv ${modelFile}.part ${modelFile}
    '';
  };
  preset = pkgs.writeText "local-llm-models.ini" ''
    version = 1
    [${modelId}]
    model = ${modelFile}
    load-on-startup = false
    n-gpu-layers = 999
    ctx-size = 32768
    parallel = 1
    jinja = true
    flash-attn = on
    sleep-idle-seconds = 900
  '';
in
{
  home.packages = [
    llama
    download
  ];

  systemd.user.services.local-llm = {
    Unit.Description = "On-demand Huihui Qwen3.6 via llama.cpp Vulkan";
    Install.WantedBy = [ "default.target" ];
    Service = {
      ExecStartPre = "${download}/bin/local-llm-download";
      ExecStart = "${llama}/bin/llama-server --host 127.0.0.1 --port 8081 --models-preset ${preset} --models-max 1";
      TimeoutStartSec = "infinity";
      Restart = "on-failure";
      RestartSec = 30;
    };
  };

  # OpenCode 2.x schema; keep existing hosted providers/default selection available.
  xdg.configFile."opencode/opencode.jsonc".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    providers.framework = {
      name = "Framework (offline)";
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = "http://127.0.0.1:8081/v1";
        apiKey = "local";
        headerTimeout = 900000;
        chunkTimeout = 900000;
      };
      models.${modelId} = {
        name = "Huihui Qwen3.6 35B A3B Q4_K (Framework)";
        limit = {
          context = 32768;
          output = 8192;
        };
        capabilities = {
          tools = true;
          input = [ "text" ];
          output = [ "text" ];
        };
      };
    };
  };
}
