WORKSPACE := $(CURDIR)
CONFIG    := $(WORKSPACE)/.devcontainer/devcontainer.json
SET_ENV   := $(WORKSPACE)/.devcontainer/scripts/set_env.sh

# コンテナへ引き渡す環境変数
REMOTE_ENVS = \
	--remote-env AWS_ACCESS_KEY_ID=$${AWS_ACCESS_KEY_ID} \
	--remote-env AWS_SECRET_ACCESS_KEY=$${AWS_SECRET_ACCESS_KEY} \
	--remote-env AWS_SESSION_TOKEN=$${AWS_SESSION_TOKEN} \
	--remote-env GITHUB_TOKEN=$${GITHUB_TOKEN} \
	--remote-env GITHUB_PAT=$${GITHUB_PAT}

.PHONY: up claude shell down

## コンテナを起動（初回はビルド）
up:
	devcontainer up --config $(CONFIG) --workspace-folder $(WORKSPACE)

## 指定リポジトリで Claude Code を起動
## 例: make claude DIR=group-x REPO=repo-a [PROFILE=my-aws-profile]
claude: up
	@PROFILE=$(PROFILE) REPO=$(REPO) . $(SET_ENV) && \
	devcontainer exec --config $(CONFIG) --workspace-folder $(WORKSPACE) \
		$(REMOTE_ENVS) bash -lc 'cd /workspaces/$(DIR)/$(REPO) && claude'

## コンテナ内シェルに入る
shell: up
	@PROFILE=$(PROFILE) REPO=$(REPO) . $(SET_ENV) && \
	devcontainer exec --config $(CONFIG) --workspace-folder $(WORKSPACE) \
		$(REMOTE_ENVS) bash

## コンテナを停止・削除
down:
	docker ps -aq --filter "label=devcontainer.local_folder=$(WORKSPACE)" | xargs -r docker rm -f
