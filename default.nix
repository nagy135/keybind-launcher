{ lib, stdenv, swift, swiftpm, fetchFromGitHub, apple-sdk_15 }:
let
  toml = fetchFromGitHub {
    owner = "dduan";
    repo = "TOMLDecoder";
    rev = "a2bbd2796fe3064e107de18cb56031052c4fa899";
    hash = "sha256-sazDC5JH+7v0S/ER0TeI5fAPpMj5tbyxYKiNxvsP5aE=";
  };
in stdenv.mkDerivation {
  pname = "keybind-launcher";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [ ./Package.swift ./Sources ./Tests ./config.example.toml ];
  };
  nativeBuildInputs = [ swift swiftpm ];
  buildInputs = [ apple-sdk_15 ];
  postPatch = ''
    substituteInPlace Package.swift --replace-fail \
      '.package(url: "https://github.com/dduan/TOMLDecoder.git", exact: "0.4.5")' \
      '.package(name: "TOMLDecoder", path: "${toml}")'
  '';
  installPhase = ''
    install -Dm755 "$(swiftpmBinPath)/keybind-launcher" "$out/bin/keybind-launcher"
    install -Dm644 config.example.toml "$out/share/keybind-launcher/config.example.toml"
  '';
  meta.platforms = lib.platforms.darwin;
  meta.mainProgram = "keybind-launcher";
}
