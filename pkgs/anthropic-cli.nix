{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  unzip,
}:
let
  version = "2.24.0";
  sources = {
    x86_64-linux = {
      platform = "linux_amd64.tar.gz";
      hash = "sha256-odPIO4+d4y+3lGFGFsp1xuYaOp2s1AMlb2ZtwXTeKg0=";
    };
    aarch64-linux = {
      platform = "linux_arm64.tar.gz";
      hash = "sha256-XjY4ofqwC4Xy4yPjnVr5BzO8RyU4ocmkI1Ibuv+gT0I=";
    };
    aarch64-darwin = {
      platform = "macos_arm64.zip";
      hash = "sha256-l4Xj2daU9K2HYbQ46u+TQNf3qa6u1iCTzRIFmboONv4=";
    };
  };
  source =
    sources.${stdenvNoCC.hostPlatform.system}
      or (throw "anthropic-cli: unsupported system ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "anthropic-cli";
  inherit version;

  src = fetchurl {
    url = "https://github.com/anthropics/anthropic-cli/releases/download/v${version}/ant_${version}_${source.platform}";
    inherit (source) hash;
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    installShellFiles
    unzip
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 ant $out/bin/ant
    installManPage man/man1/ant.1.gz
    installShellCompletion completions/ant.{bash,fish,zsh}
    runHook postInstall
  '';

  meta = {
    description = "CLI for the Claude API";
    homepage = "https://github.com/anthropics/anthropic-cli";
    license = lib.licenses.asl20;
    mainProgram = "ant";
    platforms = builtins.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
