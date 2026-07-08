# Claude Code 常駐 Dev Container 環境

単一の常駐 Dev Container（Docker-in-Docker）の中で複数リポジトリを開発し、
Claude Code もコンテナ内で動かす（ホストから隔離する）環境。

元記事: https://zenn.dev/finatext/articles/whole-dev-container

## 仕組み

- このディレクトリ全体がコンテナの `/workspaces` に bind マウントされる（ホストとコンテナで同じファイル実体）
- 開発対象のリポジトリは `group-x/repo-a` の形式でこの配下に clone する（`.gitignore` 済み）
- Claude Code の認証情報は `claude-config` volume に永続化され、コンテナを消しても残る
- コンテナ内には Node.js / Go / AWS CLI / GitHub CLI / Docker(DinD) / Claude Code が入る

## ホスト側の前提

| ツール | 用途 | インストール |
|---|---|---|
| Docker Desktop | コンテナ実行 | https://www.docker.com/ |
| Node.js / npm | devcontainer CLI の実行 | nodenv など任意 |
| devcontainer CLI | コンテナのビルド・起動・exec | `npm install -g @devcontainers/cli` |
| GitHub CLI (`gh`) | GITHUB_TOKEN の取得（要 `gh auth login`） | `brew install gh` |
| AWS CLI（任意） | `PROFILE=` 指定時の認証引き渡し | `brew install awscli` |
| 1Password CLI（任意） | リポジトリ別 PAT の取得 | `brew install 1password-cli` |

sudo が必要なものはない。任意ツールが未インストールでも動く（自動スキップ）。

## 初回セットアップ

```bash
git clone https://github.com/6in/dind-dev-workspace.git ~/workspaces/dind-dev-workspace
cd ~/workspaces/dind-dev-workspace

# Claude Code の権限設定と MCP 設定を雛形から作成（内容を確認してから配置すること）
mkdir -p .claude
cp .claude-settings.json.example .claude/settings.json
cp .mcp.json.example .mcp.json

make up      # コンテナのビルド・起動（初回は数分かかる）
make shell   # コンテナ内シェルに入る
claude       # 初回のみ OAuth ログイン
```

> `.claude/settings.json`（権限の allow/deny）と `.mcp.json`（MCP サーバー定義）は
> clone した人の環境で自動的に効いてしまう設定のため、**リポジトリにはコミットせず**
> 雛形（`*.example`）だけを管理している。

OAuth ログインはブラウザが自動で開けないため、表示された URL をホストのブラウザで開き、
認証コードをコンテナ側に貼り付ける。認証情報は volume に保存されるので **初回のみ**。

> **注意**: ホスト側で `ANTHROPIC_API_KEY` を設定していると OAuth より優先されて
> API 従量課金になる。コンテナ内で `echo $ANTHROPIC_API_KEY` が空なことを確認しておく。

## 日常の使い方

```bash
# 開発するリポジトリを clone（グループ/リポジトリの2階層で配置）
mkdir -p group-x
gh repo clone owner/repo-a group-x/repo-a

# 指定リポジトリで Claude Code を起動
make claude DIR=group-x REPO=repo-a

# AWS 認証を引き渡す場合
make claude DIR=group-x REPO=repo-a PROFILE=my-aws-profile

# コンテナ内シェルに入る / コンテナを停止・削除
make shell
make down    # 認証情報は volume に残るので再ログインは不要
```

`make claude` は起動時に `set_env.sh` で `gh auth token`（および PROFILE 指定時は AWS 認証、
1Password CLI があればリポジトリ別 PAT）を取得し、`--remote-env` でコンテナに引き渡す。

## VSCode でソースを確認・編集する

### ソース確認・軽い編集だけなら

ホストの VSCode で clone したフォルダ（例: `group-x/repo-a`）をそのまま開くだけでよい。
bind マウントなのでコンテナ内の Claude Code が加えた変更は即座に反映され、
逆に VSCode での編集もコンテナ側にそのまま見える。git 操作もどちらから行ってもよい。

ただしコード補完・定義ジャンプは**ホスト側のツールチェーン**を使うため、
Go などホストに入れていない言語では言語サーバーが警告を出す。

### 補完までフルに効かせたいなら（コンテナに接続）

コンテナ内の Go / Node を使った IDE 機能を利用する場合は、起動中のコンテナに接続する：

1. `make up` でコンテナが起動していることを確認
2. VSCode のコマンドパレット（`Cmd+Shift+P`）で
   **「Dev Containers: Attach to Running Container...」** を選択
   （[Dev Containers 拡張](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) が必要）
3. `vsc-dind-dev-workspace-...` という名前のコンテナを選択
4. 開いたウィンドウで `/workspaces/group-x/repo-a` をフォルダとして開く

コンテナは Claude Code と共有なので、環境が二重に増えることはない。

## ファイル構成

```
.
├── .devcontainer/
│   ├── devcontainer.json        # Ubuntu 24.04 + DinD/Node/Go/aws-cli/gh/claude-code features
│   ├── devcontainer-lock.json   # feature バージョンの固定
│   └── scripts/set_env.sh       # gh/AWS/1Password の認証取得（未導入ツールは自動スキップ）
├── .claude-settings.json.example  # 権限設定の雛形 → .claude/settings.json にコピーして使う
├── .mcp.json.example            # MCP 設定の雛形 → .mcp.json にコピーして使う
├── .claude/settings.json        # （gitignore）Claude Code の permissions（allow/deny）
├── .mcp.json                    # （gitignore）MCP サーバー定義（トークンは ${GITHUB_PAT} 参照）
├── Makefile                     # make up / claude / shell / down
└── group-x/repo-a ...           # 開発対象リポジトリ（.gitignore 済み、各自 clone）
```

## 注意点・ハマりどころ（元記事より）

- **volume の所有権**: `claude-config` volume は初回 root 所有になるため、
  `postStartCommand` で `chown` している（readonly の settings.json への警告は無視してよい）
- **ホストの `~/.claude/settings.json`** がコンテナに readonly マウントされ、全体設定として共有される
- **MCP 設定の上書き**: `~/.claude.json` の `projects` 配下に空エントリがあると
  `.mcp.json` の共通定義が打ち消されることがある
- **DinD のストレージ**: イメージやキャッシュが `dind-storage` volume に蓄積するため、
  コンテナ内で定期的に `docker system prune` する
- **隔離の限界**: 起動ディレクトリの限定だけでは完全に隔離できないため、
  `settings.json` の deny ルール（`~/.ssh` や `~/.aws` の読み取り禁止など）と運用でカバーする
