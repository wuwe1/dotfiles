# dotfiles

一个人在任何机器上的编辑器、shell 和桌面，做成 home-manager 模块（flake.nix 的 homeManagerModules）。

## 边界

- 判断标准：换一个人用，这项设置还该不该生效。不该的放这里；仍要工作的（代理、SSH、部署、会话归档）放管机器的仓库。
- 这里不知道有哪些机器。用哪个版本由引用它的 flake 决定（它的 flake.lock），nixpkgs 和 home-manager 也跟随它。
- 不放 secret，也不放个人信息：邮箱、账号、机器名、地址、家目录路径、私人笔记。这个仓库会连同历史一起公开。

## 验证

- `nix develop -c ./check`，每个 commit 都会跑（`git config core.hooksPath .githooks`）。
- tests/ 按部署出去的样子运行配置：flake.nix 里 homeConfigurations.test-<system> 是一个不属于任何人的 home。
