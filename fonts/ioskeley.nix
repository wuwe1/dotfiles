# Ioskeley Mono, the monospace font of every terminal here (Ghostty, kitty), the build with
# ligatures, hinted. Its Term variant: the plain one draws —, …, ①, arrows and the like two cells
# wide, while a terminal gives them one (Unicode's East Asian Ambiguous width), so they spill over
# the next character and "——" shows as one squashed dash. Term draws them in one cell.
{ stdenvNoCC, fetchzip }:
stdenvNoCC.mkDerivation rec {
  pname = "ioskeley-mono-term";
  version = "2.2.0";
  src = fetchzip {
    url = "https://github.com/ahatem/IoskeleyMono/releases/download/v${version}/IoskeleyMono-Term.zip";
    stripRoot = false;
    hash = "sha256-YBEV7pIOzc0zbmjnAEL0EXJ1/X0J/BOBsIyP3lP484A=";
  };
  installPhase = "install -Dm644 -t $out/share/fonts/truetype Normal/Hinted/*.ttf";
  # The name programs ask for
  passthru.family = "Ioskeley Mono Term";
}
