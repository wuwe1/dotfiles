# LXGW WenKai Mono, the Chinese of every terminal here: its regular and medium (bold) weights only.
# nixpkgs' lxgw-wenkai has three weights of both WenKai and WenKai Mono, 25 MB each, 157 MB in all;
# these two are 49 MB.
{ runCommand, lxgw-wenkai }:
runCommand "lxgw-wenkai-mono-${lxgw-wenkai.version}"
  {
    # The name programs ask for
    passthru.family = "LXGW WenKai Mono";
  }
  ''
    install -Dm644 -t $out/share/fonts/truetype ${lxgw-wenkai}/share/fonts/truetype/LXGWWenKaiMono-{Regular,Medium}.ttf
  ''
